class InstagramMessage < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  belongs_to :instagram_contact
  belongs_to :instagram_conversation
  belongs_to :incoming_webhook, optional: true
  has_one :instagram_message_llm_metadata, dependent: :destroy

  enum :direction, {
    inbound: "inbound",
    outbound: "outbound"
  }, validate: true

  # One kind per message. When a message is several things, the first that applies in type_for wins.
  MESSAGE_TYPES = %w[button_tap voice_note image video story_reply story_mention shared_post file text follow_up other].freeze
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
  scope :ordered_chronologically, -> { order(Arel.sql("COALESCE(sent_at, received_at, created_at) ASC"), id: :asc) }
  scope :inbound_scope, -> { where(direction: "inbound") }
  scope :outbound_scope, -> { where(direction: "outbound") }
  scope :customer_scope, -> { where(role: "customer") }
  scope :assistant_scope, -> { where(role: "assistant") }
  scope :human_scope, -> { where(role: "human") }
  scope :not_failed, -> { where.not(status_id: statuses.where(slug: "message_failed").select(:id)) }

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
    return "sent a photo" if image_urls.any?
    return payload.dig("message", "text") if payload.dig("message", "text").present?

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

  def audio_url
    attachment = Array(payload.dig("message", "attachments")).find { |item| item.is_a?(Hash) && item["type"] == "audio" }
    url = attachment&.dig("payload", "url").to_s
    url if url.start_with?("https://")
  end

  def best_timestamp
    received_at || sent_at || created_at
  end

  def timestamp
    best_timestamp
  end

  def inbound_customer?
    inbound? && customer?
  end

  def failed?
    status&.slug == "message_failed"
  end

  def outbound_assistant?
    outbound? && assistant?
  end

  def provider_payload
    payload
  end

  def mark_received!
    assign_status_without_disposition!("message_received")
    save!
  end

  def mark_sent!(response_payload:)
    assign_status_without_disposition!("message_sent")
    self.payload = response_payload
    self.error_message = nil if has_attribute?(:error_message)
    save!
  end

  def mark_draft!(response_payload:)
    assign_status_without_disposition!("message_draft")
    self.payload = response_payload
    save!
  end

  def mark_failed!(error:, response_payload: nil)
    self.status = self.class.status_by_slug!("message_failed")
    self.disposition = failure_disposition_for(error)
    self.payload = response_payload if response_payload
    self.error_message = error.to_s if has_attribute?(:error_message)
    save!
  end

  def llm_metadata
    instagram_message_llm_metadata&.payload || {}
  end

  def llm_metadata=(value)
    record = instagram_message_llm_metadata || build_instagram_message_llm_metadata
    record.payload = value || {}
  end

  def record_llm_metadata!(payload)
    return if payload.blank?

    record = instagram_message_llm_metadata || build_instagram_message_llm_metadata
    record.payload = payload
    record.save!
  end

  def failure_disposition_for(error)
    failed_status = status || self.class.status_by_slug!("message_failed")
    return unless failed_status.requires_disposition?

    failed_status.dispositions.active.find_by(
      slug: Messaging::FailureDisposition.slug_for(error_message: error.to_s)
    )
  end

  private

  def assign_status_without_disposition!(slug)
    self.status = self.class.status_by_slug!(slug)
    self.disposition = status.dispositions.active.first if status.requires_disposition?
    self.disposition = nil unless status.requires_disposition?
  end

  def assign_default_status_and_disposition
    return if status.present?

    default_status = self.class.statuses.find_by(slug: "message_received")
    return unless default_status

    self.status = default_status
    self.disposition = default_status.dispositions.active.first if default_status.requires_disposition?
  end
end
