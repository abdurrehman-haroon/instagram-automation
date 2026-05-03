class Status < ApplicationRecord
  has_many :dispositions, -> { where(is_active: true).order(:position, :id) }, dependent: :destroy

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { scope: :statusable_type }
  validates :statusable_type, presence: true
  validates :position, numericality: { only_integer: true }
  validates :requires_disposition, inclusion: { in: [true, false] }

  scope :for_model, ->(model_name) { where(statusable_type: model_name.to_s) }

  def self.fetch_for_model!(model_name:, slug:)
    for_model(model_name).find_by!(slug: slug.to_s)
  end

  def self.ensure_conversation_defaults_for!
    active = upsert_status!(
      model_name: "InstagramConversation",
      slug: "active",
      name: "Active",
      position: 10,
      requires_disposition: true
    )
    closed = upsert_status!(
      model_name: "InstagramConversation",
      slug: "closed",
      name: "Closed",
      position: 20,
      requires_disposition: true
    )

    active_rows = [
      ["General", "general", 10]
    ]
    closed_rows = [
      ["Resolved", "resolved", 10]
    ]

    ensure_dispositions!(active, active_rows)
    ensure_dispositions!(closed, closed_rows)
    disable_missing_dispositions!(active, active_rows)
    disable_missing_dispositions!(closed, closed_rows)

    active
  end

  def self.ensure_message_defaults_for!
    received = upsert_status!(
      model_name: "InstagramMessage",
      slug: "message_received",
      name: "Message Received",
      position: 110,
      requires_disposition: false
    )
    sent = upsert_status!(
      model_name: "InstagramMessage",
      slug: "message_sent",
      name: "Message Sent",
      position: 120,
      requires_disposition: false
    )
    failed = upsert_status!(
      model_name: "InstagramMessage",
      slug: "message_failed",
      name: "Message Failed",
      position: 130,
      requires_disposition: true
    )
    draft = upsert_status!(
      model_name: "InstagramMessage",
      slug: "message_draft",
      name: "Message Draft",
      position: 140,
      requires_disposition: false
    )

    failed_rows = [
      ["Permission Error", "permission_error", 10],
      ["Token Error", "token_error", 20],
      ["Rate Limit", "rate_limit", 30],
      ["Network Error", "network_error", 40],
      ["Unknown Error", "unknown_error", 50]
    ]
    ensure_dispositions!(failed, failed_rows)
    disable_missing_dispositions!(failed, failed_rows)
    disable_missing_dispositions!(received, [])
    disable_missing_dispositions!(sent, [])
    disable_missing_dispositions!(draft, [])

    received
  end

  def self.ensure_comment_reply_defaults_for!
    sent = upsert_status!(
      model_name: "InstagramComment",
      slug: "comment_reply_sent",
      name: "Comment Reply Sent",
      position: 210,
      requires_disposition: false
    )
    failed = upsert_status!(
      model_name: "InstagramComment",
      slug: "comment_reply_failed",
      name: "Comment Reply Failed",
      position: 220,
      requires_disposition: true
    )
    skipped = upsert_status!(
      model_name: "InstagramComment",
      slug: "comment_reply_skipped",
      name: "Comment Reply Skipped",
      position: 230,
      requires_disposition: false
    )

    failed_rows = [
      ["Permission Error", "permission_error", 10],
      ["Token Error", "token_error", 20],
      ["Rate Limit", "rate_limit", 30],
      ["Network Error", "network_error", 40],
      ["Unknown Error", "unknown_error", 50]
    ]
    ensure_dispositions!(failed, failed_rows)
    disable_missing_dispositions!(failed, failed_rows)
    disable_missing_dispositions!(sent, [])
    disable_missing_dispositions!(skipped, [])

    sent
  end

  def self.ensure_dispositions!(status, rows)
    rows.each do |name, slug, position|
      disposition = Disposition.find_or_initialize_by(status: status, slug: slug)
      disposition.name = name
      disposition.position = position
      disposition.is_active = true
      disposition.save! if disposition.new_record? || disposition.changed?
    end
  end

  def self.disable_missing_dispositions!(status, rows)
    allowed_slugs = rows.map { |_name, slug, _position| slug }
    Disposition.where(status: status).where.not(slug: allowed_slugs).update_all(is_active: false, updated_at: Time.current)
  end

  def self.upsert_status!(model_name:, slug:, name:, position:, requires_disposition:)
    status = find_or_initialize_by(
      statusable_type: model_name.to_s,
      slug: slug
    )
    status.name = name
    status.position = position
    status.requires_disposition = requires_disposition
    status.save! if status.new_record? || status.changed?
    status
  end
end
