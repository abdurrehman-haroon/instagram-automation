class InstagramComment < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  belongs_to :incoming_webhook, optional: true
  belongs_to :instagram_contact, optional: true

  enum :role, {
    customer: "customer",
    assistant: "assistant",
    human: "human"
  }, validate: true

  validates :comment_id, presence: true, uniqueness: true
  validates :role, presence: true

  before_validation :assign_default_status_and_role, on: :create

  scope :recent_first, -> { order(created_at: :desc, id: :desc) }
  scope :with_relations, -> { includes(:status, :disposition, :incoming_webhook) }
  scope :by_role, ->(role) { where(role: role) }
  scope :assistant_replies_to, ->(parent_ids) { where(role: "assistant", parent_comment_id: Array(parent_ids).compact_blank.uniq) }
  scope :legacy_assistant_replies, -> { where(role: "assistant", parent_comment_id: nil) }

  def self.assistant_reply_recorded_for?(parent_ids)
    ids = Array(parent_ids).compact_blank.uniq
    return false if ids.blank?
    return true if assistant_replies_to(ids).exists?

    legacy_assistant_replies.find_each.any? { |assistant_comment| ids.include?(assistant_comment.parent_comment_id.to_s) }
  end

  def summary
    reply_text.to_s.strip.presence || comment_text || "comment"
  end

  def apply_webhook_event!(incoming_webhook)
    self.incoming_webhook = incoming_webhook if incoming_webhook_id.blank?
    assign_direct_identity_fields_from_webhook(incoming_webhook)
    self.payload = {
      "entry" => incoming_webhook.entry_payload,
      "event" => incoming_webhook.event,
      "comment" => incoming_webhook.comment_payload,
      "media" => incoming_webhook.event["media"],
      "comment_id" => comment_id
    }.compact
    if new_record? || changed?
      save!
    else
      touch
    end
  end

  def comment_text
    direct_column_value(:comment_text) ||
      payload.dig("event", "comment", "text").to_s.strip.presence
  end

  def commenter_id
    direct_column_value(:commenter_id) ||
      payload.dig("event", "comment", "from", "id").to_s.strip.presence ||
      payload.dig("event", "from", "id").to_s.strip.presence ||
      incoming_webhook&.sender_id.to_s.strip.presence
  end

  def commenter_username
    direct_column_value(:commenter_username) ||
      payload.dig("event", "comment", "from", "username").to_s.strip.presence ||
      payload.dig("event", "from", "username").to_s.strip.presence
  end

  def media_id
    direct_column_value(:media_id) ||
      payload.dig("event", "media", "id").to_s.strip.presence ||
      payload.dig("event", "comment", "media", "id").to_s.strip.presence
  end

  def parent_comment_id
    direct_column_value(:parent_comment_id) ||
      payload.dig("event", "comment", "parent_id").to_s.strip.presence ||
      payload["parent_comment_id"].to_s.strip.presence
  end

  def platform_comment_id_value
    direct_column_value(:platform_comment_id) || comment_id.to_s.strip.presence
  end

  def provider_action
    payload["action"].to_s.strip.presence
  end

  def business_echo?(account)
    commenter_id.present? && commenter_id == account&.ig_user_id.to_s
  end

  def reply_thread?
    parent_comment_id.present?
  end

  def owned_media_context?
    media_id.present?
  end

  def duplicate_replied?
    return true if status&.slug.to_s == "comment_reply_sent"

    self.class.assistant_reply_recorded_for?([ platform_comment_id_value, comment_id ])
  end

  def mark_skipped!(reason:, role: "customer", incoming_webhook: nil)
    self.incoming_webhook = incoming_webhook if incoming_webhook && incoming_webhook_id.blank?
    self.status = self.class.status_by_slug!("comment_reply_skipped") unless status&.slug.to_s == "comment_reply_sent"
    self.role = role.to_s.presence || "customer"
    self.skip_reason = reason if has_attribute?(:skip_reason)
    assign_platform_comment_id_if_supported
    save! if new_record? || changed?
    self.payload = payload.merge(
      "provider" => "meta_graph",
      "action" => "comment_reply",
      "comment_id" => comment_id,
      "skipped" => true,
      "reason" => reason
    ).compact
    touch
  end

  def mark_sent!(response:, reply_text:)
    self.reply_text = reply_text
    self.status = self.class.status_by_slug!("comment_reply_sent")
    assign_platform_comment_id_if_supported
    save! if new_record? || changed?
    self.payload = {
      "provider" => "meta_graph",
      "action" => "comment_reply",
      "comment_id" => comment_id,
      "request" => { "message" => reply_text },
      "response" => response
    }.compact
    touch
  end

  def mark_failed!(error:)
    error_message = "#{error.class}: #{error.message}"
    self.reply_text = reply_text.to_s.presence
    self.status = self.class.status_by_slug!("comment_reply_failed")
    self.disposition = status.dispositions.active.find_by(
      slug: Messaging::FailureDisposition.slug_for(error_message: error_message)
    )
    self.role = "customer" if role.blank?
    self.error_message = error_message if has_attribute?(:error_message)
    assign_platform_comment_id_if_supported
    save! if new_record? || changed?
    self.payload = {
      "provider" => "meta_graph",
      "action" => "comment_reply",
      "comment_id" => comment_id.to_s.presence,
      "error" => error_message
    }.compact
    touch
  end

  def handoff_email_sent?
    return handoff_email_sent_at.present? if has_attribute?(:handoff_email_sent_at)

    payload["handoff_email_sent"] == true
  end

  def mark_handoff_email_sent!
    if has_attribute?(:handoff_email_sent_at)
      update!(handoff_email_sent_at: Time.current)
    else
      self.payload = payload.merge("handoff_email_sent" => true)
      touch
    end
  end

  def event_timestamp
    raw = payload.dig("event", "timestamp")
    return nil if raw.blank?

    value = raw.to_i
    return nil if value.zero?
    return Time.zone.at(value / 1000.0) if value > 999_999_999_999

    Time.zone.at(value)
  rescue StandardError
    nil
  end

  def record_assistant_reply!(response:, reply_text:, parent_comment_id:)
    self.role = "assistant"
    self.reply_text = reply_text
    self.platform_comment_id = comment_id
    self.parent_comment_id = parent_comment_id
    self.comment_text = reply_text
    self.status = self.class.status_by_slug!("comment_reply_sent")
    save! if new_record? || changed?
    self.payload = {
      "provider" => "meta_graph",
      "action" => "comment_reply",
      "comment_id" => comment_id,
      "parent_comment_id" => parent_comment_id,
      "request" => { "message" => reply_text },
      "response" => response
    }.compact
    touch
  end

  private

  def direct_column_value(attribute)
    return unless has_attribute?(attribute)

    self[attribute].to_s.strip.presence
  end

  def assign_direct_identity_fields_from_webhook(incoming_webhook)
    event = incoming_webhook.event
    comment = incoming_webhook.comment_payload
    self.platform_comment_id = comment["id"].to_s.strip.presence || comment_id
    self.media_id = event.dig("media", "id").to_s.strip.presence || comment.dig("media", "id").to_s.strip.presence
    self.parent_comment_id = comment["parent_id"].to_s.strip.presence || payload["parent_comment_id"].to_s.strip.presence
    self.commenter_id = comment.dig("from", "id").to_s.strip.presence ||
      event.dig("from", "id").to_s.strip.presence ||
      incoming_webhook.sender_id.to_s.strip.presence
    self.commenter_username = comment.dig("from", "username").to_s.strip.presence ||
      event.dig("from", "username").to_s.strip.presence
    self.comment_text = comment["text"].to_s.strip.presence
  end

  def assign_platform_comment_id_if_supported
    self.platform_comment_id ||= comment_id
  end

  def assign_default_status_and_role
    self.role ||= "customer"
    return if status.present?

    default_status = self.class.statuses.find_by(slug: "comment_reply_skipped") || self.class.statuses.order(:position, :id).first
    return unless default_status

    self.status = default_status
    self.disposition = default_status.dispositions.active.first if default_status.requires_disposition?
  end
end
