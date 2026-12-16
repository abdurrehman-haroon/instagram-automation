class InstagramConversation < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  DEFAULT_CONVERSATION_STATE = {
    "stage" => "new_or_unclear",
    "conversation_kind" => "unclear",
    "language" => "unknown",
    "refused" => [],
    "ask_counts" => {},
    "last_asked" => nil,
    "inappropriate_quiet" => false,
    "routing_status" => "awaiting_customer",
    "human_review_recommended" => false,
    "ready_for_human_followup" => false
  }.freeze

  STAGES = %w[
    new_or_unclear
    needs_product_reference
    has_product_reference
    faq_only
    answered_faq
    needs_buyer_intent
    needs_phone
    needs_city
    needs_address
    needs_size_or_variation
    ready_for_human
    handoff_active
    soft_closed
  ].freeze
  CONVERSATION_KINDS = %w[product_intake faq other_page unclear].freeze
  ROUTING_STATUSES = %w[
    needs_reference
    needs_customer_details
    human_review_recommended
    ready_for_human_followup
    faq_resolved
    awaiting_customer
    soft_closed
  ].freeze

  WORKFLOW_STATUS_BY_ROUTING = {
    "needs_reference" => "needs_reference",
    "needs_customer_details" => "needs_customer_details",
    "human_review_recommended" => "human_review_recommended",
    "ready_for_human_followup" => "ready_for_human_followup",
    "faq_resolved" => "faq_resolved",
    "awaiting_customer" => "awaiting_customer",
    "soft_closed" => "soft_closed"
  }.freeze

  WORKFLOW_DISPOSITION_BY_STAGE = {
    "new_or_unclear" => "new_or_unclear",
    "needs_product_reference" => "needs_product_reference",
    "has_product_reference" => "has_product_reference",
    "faq_only" => "faq_only",
    "answered_faq" => "answered_faq",
    "needs_buyer_intent" => "needs_buyer_intent",
    "needs_phone" => "needs_phone",
    "needs_city" => "needs_city",
    "needs_address" => "needs_address",
    "needs_size_or_variation" => "needs_size_or_variation",
    "ready_for_human" => "ready_for_human",
    "handoff_active" => "handoff_active",
    "soft_closed" => "soft_closed"
  }.freeze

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

  scope :recent_first, -> { order(last_message_at: :desc, updated_at: :desc) }
  scope :active, -> { joins(:status).where(statuses: { slug: "active" }) }
  scope :with_customer, -> { includes(:instagram_contact, :status, :disposition) }
  scope :handoff_active_scope, -> { where(handoff_active: true) }
  scope :ordered_by_last_message, -> { order(last_message_at: :desc, updated_at: :desc) }
  scope :missing_phone, -> { joins(:instagram_contact).where("instagram_contacts.phone_number IS NULL OR instagram_contacts.phone_number = ''") }
  scope :missing_city, -> { joins(:instagram_contact).where("instagram_contacts.city IS NULL OR instagram_contacts.city = ''") }
  scope :recent, -> { where("last_message_at >= ?", 7.days.ago) }

  before_validation :assign_default_status_and_disposition, on: :create

  def self.default_conversation_state
    DEFAULT_CONVERSATION_STATE.deep_dup
  end

  def self.normalize_conversation_state(value)
    source = value.is_a?(Hash) ? value.deep_stringify_keys : {}
    # Only known keys are kept, so ones from older designs disappear when a conversation is next saved.
    state = default_conversation_state.deep_merge(source.slice(*DEFAULT_CONVERSATION_STATE.keys))

    state["conversation_kind"] = normalize_enum(
      value: state["conversation_kind"],
      allowed: CONVERSATION_KINDS,
      fallback: "unclear"
    )
    state["stage"] = normalize_enum(
      value: state["stage"],
      allowed: STAGES,
      fallback: "new_or_unclear"
    )
    state["routing_status"] = normalize_enum(
      value: state["routing_status"],
      allowed: ROUTING_STATUSES,
      fallback: "awaiting_customer"
    )

    state["refused"] = Array(state["refused"]).map(&:to_s).compact_blank.uniq
    state["ask_counts"] = state["ask_counts"].is_a?(Hash) ? state["ask_counts"].transform_values(&:to_i) : {}
    state["inappropriate_quiet"] = ActiveModel::Type::Boolean.new.cast(state["inappropriate_quiet"]) || false
    state["language"] = state["language"].to_s.strip.presence || "unknown"

    state["human_review_recommended"] = ActiveModel::Type::Boolean.new.cast(state["human_review_recommended"])
    state["ready_for_human_followup"] = ActiveModel::Type::Boolean.new.cast(state["ready_for_human_followup"])

    state
  end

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

  def conversation_state
    self.class.normalize_conversation_state(self[:conversation_state])
  end

  def conversation_state=(value)
    super(self.class.normalize_conversation_state(value))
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
    language = conversation_state["language"]
    attributes = { handoff_active: false, handoff_at: nil, last_human_message_at: nil,
      conversation_state: self.class.default_conversation_state.merge("language" => language || "unknown"),
      last_ai_processed_message_id: instagram_messages.maximum(:id),
      follow_up_sent_at: nil }

    active_status = self.class.statuses.find_by(slug: "active")
    if active_status.present?
      attributes[:status] = active_status
      attributes[:disposition] = active_status.dispositions.active.find_by(slug: "general")
    end

    update!(attributes)
  end

  def apply_workflow_status!(state: conversation_state)
    normalized = self.class.normalize_conversation_state(state)
    status_slug = WORKFLOW_STATUS_BY_ROUTING.fetch(normalized["routing_status"], "awaiting_customer")
    status = self.class.statuses.find_by(slug: status_slug) || self.class.statuses.find_by(slug: "active")
    return unless status

    disposition_slug = WORKFLOW_DISPOSITION_BY_STAGE[normalized["stage"]]
    disposition = status.dispositions.active.find_by(slug: disposition_slug) ||
      status.dispositions.active.first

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
    self.conversation_state = self[:conversation_state]
  end

  def self.normalize_enum(value:, allowed:, fallback:)
    enum_value = value.to_s
    allowed.include?(enum_value) ? enum_value : fallback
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
