class Status < ApplicationRecord
  has_many :dispositions, -> { where(is_active: true).order(:position, :id) }, dependent: :destroy

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { scope: :statusable_type }
  validates :statusable_type, presence: true
  validates :position, numericality: { only_integer: true }
  validates :requires_disposition, inclusion: { in: [ true, false ] }

  scope :for_model, ->(model_name) { where(statusable_type: model_name.to_s) }

  # Each status per model, with its position and its dispositions as [name, slug]. A status with dispositions
  # requires one. Dispositions dropped from these lists are turned off, and records that already have one keep it.
  #
  # The bot sets the conversation statuses InstagramConversation::STATUS_BY_STAGE and the handoff methods name,
  # with the stage or handoff reason as the disposition. An admin can pick any status on the conversation page,
  # so each one keeps at least one disposition.
  CONVERSATION_STATUSES = {
    "active" => [ "Active", 10, [ [ "General", "general" ] ] ],
    "needs_reference" => [ "Needs Reference", 20, [ [ "Needs Product Reference", "needs_product_reference" ] ] ],
    "needs_customer_details" => [ "Needs Customer Details", 30,
      [ [ "Needs Phone", "needs_phone" ], [ "Needs City", "needs_city" ], [ "Needs Address", "needs_address" ] ] ],
    "human_review_recommended" => [ "Human Review Recommended", 40,
      [ [ "Needs Buyer Intent", "needs_buyer_intent" ], [ "Has Product Reference", "has_product_reference" ] ] ],
    "ready_for_human_followup" => [ "Ready For Human Follow-up", 50, [ [ "Ready For Human", "ready_for_human" ] ] ],
    "faq_resolved" => [ "FAQ Resolved", 60, [ [ "Answered FAQ", "answered_faq" ] ] ],
    "awaiting_customer" => [ "Awaiting Customer", 70, [ [ "New or Unclear", "new_or_unclear" ] ] ],
    "handoff_active" => [ "Handoff Active", 80, [ [ "Handoff Active", "handoff_active" ],
      [ "Ready For Human Follow-up", "ready_for_human_followup" ], [ "User Requested Human", "user_requested_human" ] ] ],
    "soft_closed" => [ "Soft Closed", 90, [ [ "Soft Closed", "soft_closed" ] ] ],
    "closed" => [ "Closed", 100, [ [ "Resolved", "resolved" ] ] ]
  }.freeze

  # Why a message or comment reply failed (Messaging::FailureDisposition).
  FAILURE_DISPOSITIONS = [
    [ "Permission Error", "permission_error" ], [ "Token Error", "token_error" ], [ "Rate Limit", "rate_limit" ],
    [ "Network Error", "network_error" ], [ "Unknown Error", "unknown_error" ]
  ].freeze

  MESSAGE_STATUSES = {
    "message_received" => [ "Message Received", 110, [] ],
    "message_sent" => [ "Message Sent", 120, [] ],
    "message_failed" => [ "Message Failed", 130, FAILURE_DISPOSITIONS ],
    "message_draft" => [ "Message Draft", 140, [] ]
  }.freeze

  COMMENT_STATUSES = {
    "comment_reply_sent" => [ "Comment Reply Sent", 210, [] ],
    "comment_reply_failed" => [ "Comment Reply Failed", 220, FAILURE_DISPOSITIONS ],
    "comment_reply_skipped" => [ "Comment Reply Skipped", 230, [] ]
  }.freeze

  def self.ensure_conversation_defaults_for!
    ensure_statuses!("InstagramConversation", CONVERSATION_STATUSES)
  end

  def self.ensure_message_defaults_for!
    ensure_statuses!("InstagramMessage", MESSAGE_STATUSES)
  end

  def self.ensure_comment_reply_defaults_for!
    ensure_statuses!("InstagramComment", COMMENT_STATUSES)
  end

  def self.ensure_statuses!(model_name, statuses)
    statuses.each do |slug, (name, position, dispositions)|
      status = find_or_initialize_by(statusable_type: model_name, slug: slug)
      status.update!(name: name, position: position, requires_disposition: dispositions.any?)

      dispositions.each_with_index do |(disposition_name, disposition_slug), index|
        disposition = Disposition.find_or_initialize_by(status: status, slug: disposition_slug)
        disposition.update!(name: disposition_name, position: (index + 1) * 10, is_active: true)
      end
      kept_slugs = dispositions.map { |_name, disposition_slug| disposition_slug }
      Disposition.where(status: status).where.not(slug: kept_slugs).update_all(is_active: false, updated_at: Time.current)
    end
  end
end
