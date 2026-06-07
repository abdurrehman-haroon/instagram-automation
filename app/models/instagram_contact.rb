class InstagramContact < ApplicationRecord
  include HasExternalLogPayload

  has_many :instagram_conversations, dependent: :destroy
  has_many :instagram_messages, dependent: :destroy
  has_many :instagram_comments, dependent: :nullify

  validates :ig_scoped_user_id, presence: true, uniqueness: true

  scope :recent_first, -> { order(last_seen_at: :desc, updated_at: :desc) }
  scope :profile_sync_due, ->(cutoff = 7.days.ago) { where.not(ig_scoped_user_id: [nil, ""]).where("updated_at < ?", cutoff) }

  def display_name
    username.presence || name.presence || ig_scoped_user_id
  end

  def self.upsert_from_instagram_identity!(ig_scoped_user_id:, username: nil, name: nil, seen_at: nil, payload: {})
    normalized_id = ig_scoped_user_id.to_s.strip.presence
    return if normalized_id.blank?

    find_or_initialize_by(ig_scoped_user_id: normalized_id).tap do |contact|
      contact.username ||= username.to_s.strip.presence
      contact.name ||= name.to_s.strip.presence
      contact.last_seen_at = [contact.last_seen_at, seen_at, Time.current].compact.max
      contact.payload = contact.payload.deep_merge(payload) if payload.present?
      contact.save!
    end
  end

  def timeline_events
    message_events = instagram_messages.map do |message|
      { type: "message", record: message, occurred_at: message.best_timestamp }
    end

    comment_events = instagram_comments.map do |comment|
      { type: "comment", record: comment, occurred_at: comment.event_timestamp || comment.created_at }
    end

    (message_events + comment_events).sort_by { |event| event[:occurred_at] || Time.zone.at(0) }
  end
end
