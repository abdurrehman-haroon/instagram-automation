class InstagramConversation < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload
  include NormalizesJsonAttributes

  DEFAULT_SALES_CHECKPOINT_STATE = {"product_reference_type" => "unknown", "product_reference_value" => nil,
    "commercial_checkpoints" => { "product_context_captured" => false, "pricing_discussed" => false, "delivery_discussed" => false,
      "charges_discussed" => false,"purchase_intent_confirmed" => false },
    "buyer_details" => { "phone_number_collected" => false, "phone_number_value" => nil,
      "city_status" => "missing", "city_value" => nil },
    "assistant_state" => { "next_goal" => nil, "last_checkpoint_source" => nil }
  }.freeze

  PRODUCT_REFERENCE_TYPES = %w[instagram_share external_link unknown].freeze
  CITY_STATUSES = %w[missing collected other].freeze
  CHECKPOINT_SOURCES = %w[assistant rails].freeze

  belongs_to :instagram_contact
  has_many :instagram_messages, dependent: :destroy

  validates :instagram_contact_id, uniqueness: true

  scope :recent_first, -> { order(last_message_at: :desc, updated_at: :desc) }
  scope :active, -> { joins(:status).where(statuses: { slug: "active" }) }

  before_validation :assign_default_status_and_disposition, on: :create

  def self.default_sales_checkpoint_state
    DEFAULT_SALES_CHECKPOINT_STATE.deep_dup
  end

  def self.city_statuses
    CITY_STATUSES
  end

  def self.normalize_sales_checkpoint_state(value)
    instagram_conversation_sales_checkpoint_state_normalizer(value,
      defaults: default_sales_checkpoint_state,
      product_reference_types: PRODUCT_REFERENCE_TYPES,
      city_statuses: CITY_STATUSES,
      checkpoint_sources: CHECKPOINT_SOURCES
    )
  end

  def title
    instagram_contact&.display_name || platform_conversation_id || "Conversation #{id}"
  end

  def sales_checkpoint_state
    self.class.normalize_sales_checkpoint_state(self[:sales_checkpoint_state])
  end

  def sales_checkpoint_state=(value)
    super(self.class.normalize_sales_checkpoint_state(value))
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
    attributes = { handoff_active: false, handoff_at: nil, handoff_summary: {},
      last_human_message_at: nil, ai_batch_until: nil, sales_checkpoint_state: self.class.default_sales_checkpoint_state }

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
    self.sales_checkpoint_state = self[:sales_checkpoint_state]
  end
end
