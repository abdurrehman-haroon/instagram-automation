class InstagramConversation < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  DEFAULT_CONVERSATION_STATE = {
    "stage" => "new_or_unclear",
    "conversation_kind" => "unclear",
    "product_reference_type" => "none",
    "product_reference_value" => nil,
    "product_reference_metadata" => {},
    "image_description" => nil,
    "uk_link_request_count" => 0,
    "customer_details" => {
      "phone" => nil,
      "city" => nil,
      "size" => nil,
      "variation" => nil
    },
    "faq_topics_asked" => [],
    "buyer_intent_strength" => "none",
    "intake_path" => "unknown",
    "language" => "unknown",
    "last_objective" => nil,
    "last_asked_detail" => nil,
    "asked_details" => [],
    "refused" => [],
    "ask_counts" => {},
    "last_asked" => nil,
    "inappropriate_quiet" => false,
    "last_plan_reason" => nil,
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
    needs_size_or_variation
    ready_for_human
    handoff_active
    soft_closed
  ].freeze
  # Lowest to highest. Each level is announced to the team once.
  LEAD_LEVELS = %w[interested contactable ready].freeze
  CONVERSATION_KINDS = %w[product_intake faq unclear].freeze
  PRODUCT_REFERENCE_TYPES_V2 = %w[external_link instagram_reference text_reference image_only none].freeze
  ROUTING_STATUSES = %w[
    needs_reference
    needs_customer_details
    human_review_recommended
    ready_for_human_followup
    faq_resolved
    awaiting_customer
    soft_closed
  ].freeze
  BUYER_INTENT_STRENGTHS = %w[none weak strong].freeze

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
    state = default_conversation_state.deep_merge(source)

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
    state["product_reference_type"] = normalize_enum(
      value: state["product_reference_type"],
      allowed: PRODUCT_REFERENCE_TYPES_V2,
      fallback: "none"
    )
    state["routing_status"] = normalize_enum(
      value: state["routing_status"],
      allowed: ROUTING_STATUSES,
      fallback: "awaiting_customer"
    )

    state["product_reference_value"] = state["product_reference_value"].to_s.strip.presence
    state["product_reference_metadata"] = normalize_product_reference_metadata(state["product_reference_metadata"])
    if state["product_reference_type"] == "text_reference" && external_url?(state["product_reference_value"])
      state["product_reference_type"] = "external_link"
    end
    if %w[external_link instagram_reference].include?(state["product_reference_type"]) && state["product_reference_value"].present?
      state["conversation_kind"] = "product_intake"
    end
    state["faq_topics_asked"] = Array(state["faq_topics_asked"]).map { |item| item.to_s.strip }.reject(&:blank?).uniq
    state["asked_details"] = Array(state["asked_details"]).map { |item| item.to_s.strip }.reject(&:blank?).uniq
    state["refused"] = Array(state["refused"]).map(&:to_s).compact_blank.uniq
    state["ask_counts"] = state["ask_counts"].is_a?(Hash) ? state["ask_counts"].transform_values(&:to_i) : {}
    state["inappropriate_quiet"] = ActiveModel::Type::Boolean.new.cast(state["inappropriate_quiet"]) || false
    state["uk_link_request_count"] = [ state["uk_link_request_count"].to_i, 0 ].max
    state["buyer_intent_strength"] = normalize_enum(
      value: state["buyer_intent_strength"],
      allowed: BUYER_INTENT_STRENGTHS,
      fallback: "none"
    )
    state["intake_path"] = state["intake_path"].to_s.strip.presence || "unknown"
    state["intake_path"] = "custom_order" if state["product_reference_type"] == "external_link"
    state["intake_path"] = "instagram_item" if state["product_reference_type"] == "instagram_reference"
    state["language"] = state["language"].to_s.strip.presence || "unknown"
    state["last_objective"] = state["last_objective"].to_s.strip.presence
    state["last_asked_detail"] = state["last_asked_detail"].to_s.strip.presence
    state["last_plan_reason"] = state["last_plan_reason"].to_s.strip.presence

    details = state["customer_details"].is_a?(Hash) ? state["customer_details"].deep_stringify_keys : {}
    details = default_conversation_state["customer_details"].deep_dup.merge(details)
    details["phone"] = details["phone"].to_s.strip.presence
    details["city"] = details["city"].to_s.strip.presence
    details["size"] = details["size"].to_s.strip.presence
    details["variation"] = details["variation"].to_s.strip.presence
    state["customer_details"] = details

    state["human_review_recommended"] = ActiveModel::Type::Boolean.new.cast(state["human_review_recommended"])
    state["ready_for_human_followup"] = ActiveModel::Type::Boolean.new.cast(state["ready_for_human_followup"])

    state
  end

  def title
    instagram_contact&.display_name || platform_conversation_id || "Conversation #{id}"
  end

  def handoff?
    handoff_active?
  end

  def active_status!
    self.class.status_by_slug!("active")
  end

  def closed_status!
    self.class.status_by_slug!("closed")
  end

  def raise_lead_level!(level)
    return if LEAD_LEVELS.index(level) <= (LEAD_LEVELS.index(lead_level) || -1)

    update!(lead_level: level)
    # A ready lead is announced by the handoff email.
    return if level == "ready"

    ActiveRecord.after_all_transactions_commit { Instagram::LeadAlertJob.perform_later(id, level) }
  end

  def activate_handoff!(reason: nil)
    attrs = { handoff_active: true, ai_batch_until: nil }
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

  def recent_messages_for_ai(limit:)
    instagram_messages.ordered_chronologically.limit(limit)
  end

  def mark_ai_batch_until!(timestamp)
    update!(ai_batch_until: timestamp)
  end

  def clear_ai_batch!
    update!(ai_batch_until: nil) if ai_batch_until.present?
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
      handoff_active: false, handoff_at: nil, last_human_message_at: nil, ai_batch_until: nil,
      last_ai_processed_message_id: unanswered_customer_messages.first.id - 1,
      status: active_status, disposition: active_status.dispositions.active.find_by(slug: "general")
    )
  end

  def awaiting_requested_person?
    handoff_active? && disposition&.slug == "user_requested_human" &&
      (last_human_message_at.nil? || last_human_message_at < handoff_at)
  end

  def reset_handoff_state!
    reset_time = Time.current
    latest_message_id = instagram_messages.maximum(:id)
    attributes = { handoff_active: false, handoff_at: nil, last_human_message_at: nil, ai_batch_until: nil,
      conversation_state: self.class.default_conversation_state,
      started_at: reset_time, last_ai_processed_message_id: latest_message_id,
      lead_level: nil, follow_up_sent_at: nil }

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

  def self.external_url?(value)
    value.to_s.match?(/\Ahttps?:\/\//i)
  end

  def self.normalize_product_reference_metadata(value)
    return {} unless value.is_a?(Hash)

    metadata = value.deep_stringify_keys.slice(
      "source",
      "route",
      "content_type",
      "media_id",
      "asset_url",
      "title",
      "source_attachment_types"
    )
    metadata["source_attachment_types"] = Array(metadata["source_attachment_types"]).map(&:to_s).reject(&:blank?).uniq
    metadata.transform_values { |item| item.is_a?(String) ? item.strip.presence : item }.compact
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
