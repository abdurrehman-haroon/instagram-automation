class InstagramComment < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  belongs_to :incoming_webhook, optional: true

  enum :role, {
    customer: "customer",
    assistant: "assistant",
    human: "human",
    system: "system"
  }, validate: true

  validates :comment_id, presence: true, uniqueness: true
  validates :role, presence: true

  before_validation :assign_default_status_and_role, on: :create

  scope :recent_first, -> { order(created_at: :desc, id: :desc) }
  scope :with_relations, -> { includes(:status, :disposition, :incoming_webhook) }
  scope :by_role, ->(role) { where(role: role) }

  def summary
    reply_text.to_s.strip.presence || payload.dig("event", "comment", "text").to_s.strip.presence || "comment"
  end

  def comment_text
    payload.dig("event", "comment", "text").to_s.strip.presence
  end

  def commenter_id
    payload.dig("event", "comment", "from", "id").to_s.strip.presence || incoming_webhook&.sender_id.to_s.strip.presence
  end

  def commenter_username
    payload.dig("event", "comment", "from", "username").to_s.strip.presence
  end

  def media_id
    payload.dig("event", "media", "id").to_s.strip.presence || payload.dig("event", "comment", "media", "id").to_s.strip.presence
  end

  def parent_comment_id
    payload.dig("event", "comment", "parent_id").to_s.strip.presence || payload["parent_comment_id"].to_s.strip.presence
  end

  def provider_action
    payload["action"].to_s.strip.presence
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

  private

  def assign_default_status_and_role
    self.role ||= "customer"
    return if status.present?

    default_status = self.class.statuses.find_by(slug: "comment_reply_skipped") || self.class.statuses.order(:position, :id).first
    return unless default_status

    self.status = default_status
    self.disposition = default_status.dispositions.active.first if default_status.requires_disposition?
  end
end
