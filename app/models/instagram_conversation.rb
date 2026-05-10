class InstagramConversation < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  DEFAULT_CONVERSATION_STATE = {
    "conversation_kind" => "unclear",
    "product_reference_type" => "none",
    "product_reference_value" => nil,
    "uk_link_request_count" => 0,
    "customer_details" => {
      "phone" => nil,
      "city" => nil,
      "size" => nil,
      "variation" => nil
    },
    "faq_topics_asked" => [],
    "routing_status" => "awaiting_customer",
    "human_review_recommended" => false,
    "ready_for_human_followup" => false
  }.freeze

  CONVERSATION_KINDS = %w[product_intake faq unclear].freeze
  PRODUCT_REFERENCE_TYPES_V2 = %w[external_link instagram_reference text_reference image_only none].freeze
  ROUTING_STATUSES = %w[
    needs_reference
    needs_customer_details
    human_review_recommended
    ready_for_human_followup
    faq_resolved
    awaiting_customer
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
    state["faq_topics_asked"] = Array(state["faq_topics_asked"]).map { |item| item.to_s.strip }.reject(&:blank?).uniq
    state["uk_link_request_count"] = [state["uk_link_request_count"].to_i, 0].max

    details = state["customer_details"].is_a?(Hash) ? state["customer_details"].deep_stringify_keys : {}
    details = default_conversation_state["customer_details"].deep_dup.merge(details)
    %w[phone city size variation].each do |field|
      details[field] = details[field].to_s.strip.presence
    end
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

  def activate_handoff!(reason: nil)
    attrs = { handoff_active: true, ai_batch_until: nil }
    attrs[:handoff_at] = Time.current if handoff_at.blank?

    if (closed = self.class.statuses.find_by(slug: "closed"))
      attrs[:status] = closed
      attrs[:disposition] = closed.dispositions.active.find_by(slug: "resolved")
    end
    update!(attrs)
  end

  def resolve_handoff!
    update!(handoff_active: false)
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

    anchor_time = last_human_message_at || handoff_at
    return false if anchor_time.blank?

    expires_at = anchor_time + business_content.cool_off_period_hours.hours
    expires_at.present? && expires_at > Time.current
  end

  def clear_handoff_if_expired!(business_content:)
    return false unless handoff_active?
    return false if handoff_cooldown_active?(business_content: business_content)

    reset_handoff_state!
    true
  end

  def reset_handoff_state!
    reset_time = Time.current
    latest_message_id = instagram_messages.maximum(:id)
    attributes = { handoff_active: false, handoff_at: nil, last_human_message_at: nil, ai_batch_until: nil,
      conversation_state: self.class.default_conversation_state,
      started_at: reset_time, last_ai_processed_message_id: latest_message_id }

    active_status = self.class.statuses.find_by(slug: "active")
    if active_status.present?
      attributes[:status] = active_status
      attributes[:disposition] = active_status.dispositions.active.find_by(slug: "general")
    end

    update!(attributes)
  end

  private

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
end
