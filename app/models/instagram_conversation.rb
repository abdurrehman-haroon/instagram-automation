class InstagramConversation < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  # Where the chat is in the sale. Workflow::StateResolver sets it after every turn.
  STAGES = %w[
    new_or_unclear needs_product_reference needs_buyer_intent needs_phone needs_city needs_address
    has_product_reference ready_for_human soft_closed
  ].freeze
  # The dashboard status for each stage. The disposition is the stage itself.
  STATUS_BY_STAGE = {
    "new_or_unclear" => "awaiting_customer",
    "needs_product_reference" => "needs_reference",
    "needs_buyer_intent" => "human_review_recommended",
    "has_product_reference" => "human_review_recommended",
    "needs_phone" => "needs_customer_details",
    "needs_city" => "needs_customer_details",
    "needs_address" => "needs_customer_details",
    "ready_for_human" => "ready_for_human_followup",
    "soft_closed" => "soft_closed"
  }.freeze
  # The columns the bot keeps about a chat between turns.
  CHAT_STATE_COLUMNS = %w[stage refused ask_counts last_asked inappropriate_quiet].freeze

  # Meta only allows free-form replies for 24 hours after the customer's last message.
  REPLY_WINDOW = 23.hours
  CLOSING_WORDS = %w[
    ok okay oki oky k thanks thank you so much a lot alot thx shukriya shukria theek hai thik acha bye allah hafiz
    jazakallah شکریہ ٹھیک ہے اچھا
  ].freeze

  belongs_to :instagram_contact
  has_many :instagram_messages, dependent: :destroy
  has_many :leads, dependent: :destroy
  has_many :customer_items, dependent: :destroy

  validates :instagram_contact_id, uniqueness: true
  validates :stage, inclusion: { in: STAGES }

  scope :recent_first, -> { order(last_message_at: :desc, updated_at: :desc) }
  scope :active, -> { joins(:status).where(statuses: { slug: "active" }) }
  scope :with_customer, -> { includes(:instagram_contact, :status, :disposition) }
  scope :handoff_active_scope, -> { where(handoff_active: true) }
  scope :missing_phone, -> { joins(:instagram_contact).where("instagram_contacts.phone_number IS NULL OR instagram_contacts.phone_number = ''") }
  scope :missing_city, -> { joins(:instagram_contact).where("instagram_contacts.city IS NULL OR instagram_contacts.city = ''") }
  scope :recent, -> { where("last_message_at >= ?", 7.days.ago) }

  before_validation :assign_default_status_and_disposition, on: :create

  def title
    instagram_contact&.display_name || platform_conversation_id || "Conversation #{id}"
  end

  def active_status!
    self.class.status_by_slug!("active")
  end

  def closed_status!
    self.class.status_by_slug!("closed")
  end

  def open_lead
    leads.open.first
  end

  def open_lead!
    open_lead || leads.create!(instagram_contact: instagram_contact)
  end

  def activate_handoff!(reason: nil)
    attrs = { handoff_active: true }
    attrs[:handoff_at] = Time.current unless handoff_active? && handoff_at.present?

    handoff_status = self.class.statuses.find_by(slug: "handoff_active")
    if handoff_status.present?
      attrs[:status] = handoff_status
      attrs[:disposition] = handoff_disposition_for(status: handoff_status, reason: reason)
    elsif (closed = self.class.statuses.find_by(slug: "closed"))
      attrs[:status] = closed
      attrs[:disposition] = closed.dispositions.active.find_by(slug: "resolved")
    end
    update!(attrs)
  end

  def resolve_handoff!
    # The admin has dealt with everything so far, so the bot should not answer it again.
    attrs = { handoff_active: false, last_ai_processed_message_id: instagram_messages.maximum(:id) }
    if (closed = self.class.statuses.find_by(slug: "closed"))
      attrs[:status] = closed
      attrs[:disposition] = closed.dispositions.active.find_by(slug: "resolved")
    end
    update!(attrs)
  end

  def latest_customer_message
    instagram_messages.customer_scope.inbound_scope.recent_first.first
  end

  # What the bot remembers about the chat, as one hash a turn can work on and then save with
  # update!(state.slice(*CHAT_STATE_COLUMNS)). The language is the customer's, kept on their contact.
  def chat_state
    attributes.slice(*CHAT_STATE_COLUMNS).merge("language" => instagram_contact&.language || "unknown")
  end

  def handoff_cooldown_active?(business_content:)
    return false unless handoff_active?

    # A human reply from before this handoff must not expire it early.
    anchor_time = [ last_human_message_at, handoff_at ].compact.max
    return false if anchor_time.blank?

    expires_at = anchor_time + business_content.cool_off_period_hours.hours
    expires_at.present? && expires_at > Time.current
  end

  def clear_handoff_if_expired!(business_content:)
    return false unless handoff_active?
    return false if handoff_cooldown_active?(business_content: business_content)

    unanswered_customer_messages.any? ? resume_unanswered! : reset_handoff_state!
    true
  end

  # Customer messages nobody has replied to yet, while Meta still lets us answer them.
  # Ignores a trailing "ok" or "thanks", which needs no reply.
  def unanswered_customer_messages
    last_reply_id = instagram_messages.outbound_scope.not_failed.maximum(:id) || 0
    waiting = instagram_messages.inbound_scope.customer_scope.where("instagram_messages.id > ?", last_reply_id).order(:id).to_a
    return [] if waiting.empty? || waiting.last.best_timestamp < REPLY_WINDOW.ago
    return [] if waiting.all? { |message| closing_message?(message.content) }

    waiting
  end

  # Ends the pause but keeps what is known about the customer, and leaves their messages for the bot to answer.
  def resume_unanswered!
    active_status = active_status!
    update!(
      handoff_active: false, handoff_at: nil, last_human_message_at: nil,
      last_ai_processed_message_id: unanswered_customer_messages.first.id - 1,
      status: active_status, disposition: active_status.dispositions.active.find_by(slug: "general")
    )
  end

  def awaiting_requested_person?
    handoff_active? && disposition&.slug == "user_requested_human" &&
      (last_human_message_at.nil? || last_human_message_at < handoff_at)
  end

  # The team has dealt with this visit. Its lead is closed, so the customer's next message opens a new one, and
  # what was asked or refused starts over. Their items, details, language and the chat's history and summary stay.
  def reset_handoff_state!
    open_lead&.close!
    attributes = { handoff_active: false, handoff_at: nil, last_human_message_at: nil,
      stage: "new_or_unclear", refused: [], ask_counts: {}, last_asked: nil, inappropriate_quiet: false,
      last_ai_processed_message_id: instagram_messages.maximum(:id),
      follow_up_sent_at: nil }

    active_status = self.class.statuses.find_by(slug: "active")
    if active_status.present?
      attributes[:status] = active_status
      attributes[:disposition] = active_status.dispositions.active.find_by(slug: "general")
    end

    update!(attributes)
  end

  def apply_workflow_status!
    status = self.class.statuses.find_by(slug: STATUS_BY_STAGE.fetch(stage)) || self.class.statuses.find_by(slug: "active")
    return unless status

    disposition = status.dispositions.active.find_by(slug: stage) || status.dispositions.active.first
    update!(status: status, disposition: disposition) if status_id != status.id || disposition_id != disposition&.id
  end

  private

  # Only words like "ok" and "thanks", or just emoji. A bare "??" is a nudge, not a goodbye.
  def closing_message?(text)
    return false if text.blank? || text.match?(/[?؟]/)

    (text.downcase.scan(/[[:alpha:]]+/) - CLOSING_WORDS).empty? && !text.match?(/\d/)
  end

  def assign_default_status_and_disposition
    return if status.present?

    default_status = self.class.statuses.find_by(slug: "active")
    return unless default_status

    self.status = default_status
    self.disposition = default_status.dispositions.active.find_by(slug: "general") if default_status.requires_disposition?
  end

  def handoff_disposition_for(status:, reason:)
    slug = case reason.to_s
    when "user_requested_human"
      "user_requested_human"
    when "ready_for_human_followup"
      "ready_for_human_followup"
    else
      "handoff_active"
    end

    status.dispositions.active.find_by(slug: slug) || status.dispositions.active.first
  end
end
