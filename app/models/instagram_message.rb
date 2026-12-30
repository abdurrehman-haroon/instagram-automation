class InstagramMessage < ApplicationRecord
  include FromShoppers
  include ActsAsStatusable
  include HasExternalLogPayload

  belongs_to :instagram_contact
  belongs_to :instagram_conversation
  belongs_to :incoming_webhook, optional: true
  # Our copies of image_urls, audio_url and shared_media's files (Instagram::SaveMediaJob). Deleted with the message.
  has_many_attached :photos
  has_one_attached :recording
  has_many_attached :shared_files

  enum :direction, {
    inbound: "inbound",
    outbound: "outbound"
  }, validate: true

  # One kind per message. When a message is several things, the first that applies in type_for wins.
  MESSAGE_TYPES = %w[button_tap voice_note image video story_reply story_mention shared_post ad_reply file text follow_up other].freeze
  enum :message_type, MESSAGE_TYPES.index_by(&:itself), prefix: true, validate: true

  enum :role, {
    customer: "customer",
    assistant: "assistant",
    human: "human",
    system: "system"
  }, validate: true

  validates :direction, presence: true
  validates :role, presence: true

  before_validation :assign_default_status_and_disposition, on: :create

  scope :recent_first, -> { order(Arel.sql("COALESCE(received_at, sent_at, created_at) DESC"), id: :desc) }
  scope :inbound_scope, -> { where(direction: "inbound") }
  scope :outbound_scope, -> { where(direction: "outbound") }
  scope :customer_scope, -> { where(role: "customer") }
  scope :assistant_scope, -> { where(role: "assistant") }
  scope :not_failed, -> { where.not(status_id: statuses.where(slug: "message_failed").select(:id)) }
  scope :failed, -> { where(status_id: statuses.where(slug: "message_failed").select(:id)) }
  scope :since, ->(time) { where("COALESCE(received_at, sent_at, created_at) >= ?", time) }

  # The newest message of each of these chats, by chat id. One query, for lists of chats.
  def self.latest_by_conversation(conversation_ids)
    select("DISTINCT ON (instagram_conversation_id) instagram_messages.*")
      .where(instagram_conversation_id: conversation_ids)
      .order(:instagram_conversation_id, Arel.sql("COALESCE(received_at, sent_at, created_at) DESC"), id: :desc)
      .index_by(&:instagram_conversation_id)
  end

  # The kind of message, from Instagram's message object (payload["message"]). Bot replies have none, so they are text.
  def self.type_for(message)
    message = message.to_h.deep_stringify_keys
    types = Array(message["attachments"]).filter_map { |item| item["type"].to_s if item.is_a?(Hash) }

    return "button_tap" if message.dig("quick_reply", "payload").present?
    return "voice_note" if types.include?("audio")
    return "image" if (types & %w[image animated_image]).any?
    return "video" if types.include?("video")
    return "story_reply" if message["story"].present? || message.dig("reply_to", "story").present?
    return "story_mention" if types.include?("story_mention")
    return "shared_post" if (types & %w[share ig_post ig_reel reel template]).any?
    return "ad_reply" if message.dig("referral", "source").to_s.casecmp?("ADS")
    return "file" if types.include?("file")
    return "other" if types.any? || message["is_unsupported"]

    "text"
  end

  # What the customer typed, or else what they said in a voice note.
  def customer_text
    content.presence || voice_transcript
  end

  def summary
    return content if content.present?
    return "voice note: #{voice_transcript}" if voice_transcript.present?
    return "sent a voice note" if audio_url.present?

    shared_item = Array(payload["shared_content"]).first || {}
    return "shared post: #{shared_item['title']}" if shared_item["title"].present?
    return "shared post #{shared_item['media_id']}" if shared_item["media_id"].present?
    return [ "shared a #{shared_media.label.downcase}", shared_media.caption&.squish&.truncate(200) ].compact.join(": ") if shared_media.label.in?(%w[Reel Post])
    return "sent a photo" if image_urls.any?
    return payload.dig("message", "text") if payload.dig("message", "text").present?
    return "something Instagram only shows in its own app" if payload.dig("message", "is_unsupported")

    "message"
  end

  def image_urls
    attachments = payload.dig("message", "attachments")
    Array(attachments).filter_map do |attachment|
      next unless attachment.is_a?(Hash) && attachment["type"] == "image"

      url = attachment.dig("payload", "url").to_s
      url if url.start_with?("https://")
    end
  end

  def shared_media
    Instagram::SharedMedia.new(payload["message"])
  end

  # Whether the chat pages have something to show besides the text.
  def media?
    image_urls.any? || shared_media.any?
  end

  def audio_url
    attachment = Array(payload.dig("message", "attachments")).find { |item| item.is_a?(Hash) && item["type"] == "audio" }
    url = attachment&.dig("payload", "url").to_s
    url if url.start_with?("https://")
  end

  def best_timestamp
    received_at || sent_at || created_at
  end

  def failed?
    status&.slug == "message_failed"
  end

  def mark_sent!(response_payload:)
    assign_status_without_disposition!("message_sent")
    self.payload = response_payload
    self.error_message = nil
    save!
  end

  def mark_draft!(response_payload:)
    assign_status_without_disposition!("message_draft")
    self.payload = response_payload
    save!
  end

  def mark_failed!(error:, response_payload: nil)
    self.status = self.class.status_by_slug!("message_failed")
    # The disposition says what kind of failure it was: token, permission, rate limit or network.
    failure_kind = Messaging::FailureDisposition.slug_for(error_message: error.to_s)
    self.disposition = status.dispositions.active.find_by(slug: failure_kind) if status.requires_disposition?
    self.payload = response_payload if response_payload
    self.error_message = error.to_s
    save!
  end

  # What the AI returned for this reply, and how it was made. Kept in its own log, next to the payload.
  def llm_metadata
    log_data("llm")
  end

  def llm_metadata=(value)
    stage_log("llm", value) if value.present?
  end

  private

  def assign_status_without_disposition!(slug)
    self.status = self.class.status_by_slug!(slug)
    self.disposition = status.requires_disposition? ? status.dispositions.active.first : nil
  end

  def assign_default_status_and_disposition
    assign_status_without_disposition!("message_received") if status.nil?
  end
end
