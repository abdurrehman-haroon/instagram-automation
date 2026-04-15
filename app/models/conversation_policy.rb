class ConversationPolicy < ApplicationRecord
  MODES = %w[hybrid_soft_gate strict_gate].freeze
  DEFAULT_POLICY = {
    "goal_reply_overrides" => {
      "capture_product_context" => "Please share the exact product or post you want so I can guide you properly.",
      "discuss_pricing" => "We'd be happy to help. Would you like pricing details for this item?",
      "discuss_delivery" => "Would you like delivery timing details for this item?",
      "discuss_charges" => "Would you like me to explain the delivery, customs, or other charges for this item?",
      "confirm_purchase_intent" => "Would you like to proceed with this order?",
      "handoff" => "Thanks for the details. We're reviewing the next step and will message you shortly."
    },
    "collection_replies" => {
      "phone" => "To continue with your order, please share your phone number.",
      "city" => "Thanks. Please share your city so we can finalize the delivery details."
    },
    "quick_reply_rules" => {
      "collect_city" => {
        "enabled" => true
      }
    },
    "handoff_language_terms" => [
      "hand over",
      "human assistant",
      "human team",
      "team will",
      "finalize your order",
      "finalise your order",
      "continue with you shortly"
    ]
  }.freeze

  scope :active, -> { where(is_active: true) }

  validates :key, :mode, presence: true
  validates :key, uniqueness: { scope: [ :flow_slug, :version ] }
  validates :mode, inclusion: { in: MODES }
  validates :version, numericality: { only_integer: true, greater_than: 0 }
  validate :policy_is_hash

  def policy
    value = self[:policy]
    value.is_a?(Hash) ? value.stringify_keys : {}
  end

  def effective_policy(defaults: DEFAULT_POLICY)
    merged = defaults.deep_dup.deep_merge(policy)
    merged["goal_reply_overrides"] = normalize_string_map(merged["goal_reply_overrides"])
    merged["collection_replies"] = normalize_string_map(merged["collection_replies"])
    merged["quick_reply_rules"] = merged["quick_reply_rules"].is_a?(Hash) ? merged["quick_reply_rules"].deep_stringify_keys : DEFAULT_POLICY["quick_reply_rules"].deep_dup
    merged["handoff_language_terms"] = normalize_string_array(merged["handoff_language_terms"])
    merged
  end

  private

  def policy_is_hash
    errors.add(:policy, "must be a JSON object") unless self[:policy].is_a?(Hash)
  end

  def normalize_string_map(value)
    source = value.is_a?(Hash) ? value : {}
    source.each_with_object({}) do |(key, item), acc|
      text = item.to_s.strip
      acc[key.to_s] = text if text.present?
    end
  end

  def normalize_string_array(value)
    Array(value).filter_map { |item| item.to_s.strip.presence }
  end
end
