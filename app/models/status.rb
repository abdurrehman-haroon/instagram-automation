class Status < ApplicationRecord
  has_many :dispositions, -> { where(is_active: true).order(:position, :id) }, dependent: :destroy

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { scope: :statusable_type }
  validates :statusable_type, presence: true
  validates :position, numericality: { only_integer: true }
  validates :requires_disposition, inclusion: { in: [ true, false ] }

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
    needs_reference = upsert_status!(
      model_name: "InstagramConversation",
      slug: "needs_reference",
      name: "Needs Reference",
      position: 20,
      requires_disposition: true
    )
    needs_customer_details = upsert_status!(
      model_name: "InstagramConversation",
      slug: "needs_customer_details",
      name: "Needs Customer Details",
      position: 30,
      requires_disposition: true
    )
    human_review_recommended = upsert_status!(
      model_name: "InstagramConversation",
      slug: "human_review_recommended",
      name: "Human Review Recommended",
      position: 40,
      requires_disposition: true
    )
    ready_for_human_followup = upsert_status!(
      model_name: "InstagramConversation",
      slug: "ready_for_human_followup",
      name: "Ready For Human Follow-up",
      position: 50,
      requires_disposition: true
    )
    faq_resolved = upsert_status!(
      model_name: "InstagramConversation",
      slug: "faq_resolved",
      name: "FAQ Resolved",
      position: 60,
      requires_disposition: true
    )
    awaiting_customer = upsert_status!(
      model_name: "InstagramConversation",
      slug: "awaiting_customer",
      name: "Awaiting Customer",
      position: 70,
      requires_disposition: true
    )
    handoff_active = upsert_status!(
      model_name: "InstagramConversation",
      slug: "handoff_active",
      name: "Handoff Active",
      position: 80,
      requires_disposition: true
    )
    soft_closed = upsert_status!(
      model_name: "InstagramConversation",
      slug: "soft_closed",
      name: "Soft Closed",
      position: 90,
      requires_disposition: true
    )
    closed = upsert_status!(
      model_name: "InstagramConversation",
      slug: "closed",
      name: "Closed",
      position: 100,
      requires_disposition: true
    )

    active_rows = [
      [ "General", "general", 10 ],
      [ "New or Unclear", "new_or_unclear", 20 ],
      [ "Has Product Reference", "has_product_reference", 30 ],
      [ "Needs Buyer Intent", "needs_buyer_intent", 40 ]
    ]
    needs_reference_rows = [
      [ "Needs Product Reference", "needs_product_reference", 10 ],
      [ "Needs Custom Order Link", "needs_custom_order_link", 20 ],
      [ "Needs Instagram Reference", "needs_instagram_reference", 30 ],
      [ "Image-only or Unclear", "image_only_or_unclear", 40 ]
    ]
    needs_customer_details_rows = [
      [ "Needs Phone", "needs_phone", 10 ],
      [ "Needs City", "needs_city", 20 ],
      [ "Needs Size or Variation", "needs_size_or_variation", 30 ],
      [ "Needs Address", "needs_address", 40 ]
    ]
    human_review_rows = [
      [ "Has Product Reference", "has_product_reference", 10 ],
      [ "Needs Buyer Intent", "needs_buyer_intent", 20 ],
      [ "Human Review Recommended", "human_review_recommended", 30 ]
    ]
    ready_rows = [
      [ "Ready For Human", "ready_for_human", 10 ],
      [ "Ready For Human Follow-up", "ready_for_human_followup", 20 ]
    ]
    faq_rows = [
      [ "FAQ Only", "faq_only", 10 ],
      [ "Answered FAQ", "answered_faq", 20 ]
    ]
    awaiting_rows = [
      [ "Awaiting Customer", "awaiting_customer", 10 ],
      [ "New or Unclear", "new_or_unclear", 20 ]
    ]
    handoff_rows = [
      [ "Handoff Active", "handoff_active", 10 ],
      [ "Ready For Human Follow-up", "ready_for_human_followup", 20 ],
      [ "User Requested Human", "user_requested_human", 30 ]
    ]
    soft_closed_rows = [
      [ "Soft Closed", "soft_closed", 10 ]
    ]
    closed_rows = [
      [ "Resolved", "resolved", 10 ],
      [ "Soft Closed", "soft_closed", 20 ]
    ]

    ensure_dispositions!(active, active_rows)
    ensure_dispositions!(needs_reference, needs_reference_rows)
    ensure_dispositions!(needs_customer_details, needs_customer_details_rows)
    ensure_dispositions!(human_review_recommended, human_review_rows)
    ensure_dispositions!(ready_for_human_followup, ready_rows)
    ensure_dispositions!(faq_resolved, faq_rows)
    ensure_dispositions!(awaiting_customer, awaiting_rows)
    ensure_dispositions!(handoff_active, handoff_rows)
    ensure_dispositions!(soft_closed, soft_closed_rows)
    ensure_dispositions!(closed, closed_rows)
    disable_missing_dispositions!(active, active_rows)
    disable_missing_dispositions!(needs_reference, needs_reference_rows)
    disable_missing_dispositions!(needs_customer_details, needs_customer_details_rows)
    disable_missing_dispositions!(human_review_recommended, human_review_rows)
    disable_missing_dispositions!(ready_for_human_followup, ready_rows)
    disable_missing_dispositions!(faq_resolved, faq_rows)
    disable_missing_dispositions!(awaiting_customer, awaiting_rows)
    disable_missing_dispositions!(handoff_active, handoff_rows)
    disable_missing_dispositions!(soft_closed, soft_closed_rows)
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
      [ "Permission Error", "permission_error", 10 ],
      [ "Token Error", "token_error", 20 ],
      [ "Rate Limit", "rate_limit", 30 ],
      [ "Network Error", "network_error", 40 ],
      [ "Unknown Error", "unknown_error", 50 ]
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
      [ "Permission Error", "permission_error", 10 ],
      [ "Token Error", "token_error", 20 ],
      [ "Rate Limit", "rate_limit", 30 ],
      [ "Network Error", "network_error", 40 ],
      [ "Unknown Error", "unknown_error", 50 ]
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
