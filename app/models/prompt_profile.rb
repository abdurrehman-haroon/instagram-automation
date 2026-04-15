class PromptProfile < ApplicationRecord
  DEFAULT_PROFILE = {
    "max_context_messages" => 10,
    "fallback_reply_text" => "Thanks for your message. A team member can help with exact details.",
    "output_example" => {
      "reply_text" => "Please share the exact product you want so I can guide you properly.",
      "intent" => "product_inquiry",
      "checkpoint_updates" => {
        "pricing_discussed" => false,
        "delivery_discussed" => false,
        "charges_discussed" => false,
        "purchase_intent_confirmed" => false
      },
      "next_goal" => "capture_product_context",
      "contact_request" => {
        "request_phone" => false,
        "request_city" => false,
        "city_quick_replies" => false
      },
      "handoff_ready" => false
    },
    "response_format_rules" => [
      "Return exactly one raw JSON object.",
      "Do not wrap the JSON in markdown fences.",
      "Do not add prose, explanations, greetings, or notes before or after the JSON.",
      "Do not include any keys other than the required schema keys.",
      "Put every customer-facing word only inside \"reply_text\".",
      "If uncertain, still return a complete JSON object using conservative defaults.",
      "Ignore any generic formatting instruction that suggests markdown code blocks. The response must be raw JSON only."
    ],
    "assistant_rules" => [
      "Keep replies brief and natural.",
      "Answer directly, then ask at most one useful follow-up question.",
      "Use the retrieved business context as the authoritative source for business facts.",
      "If the retrieved context does not answer a factual business question, say the team will confirm rather than inventing details.",
      "If the customer shares an external product link, treat it as a custom shipment product reference and continue the same buyer flow.",
      "Do not claim you fetched or verified anything from external product links.",
      "Ask for at most one major missing checkpoint per turn.",
      "Only request phone after the product context, pricing, delivery, charges, and purchase intent are sufficiently covered.",
      "Only request city when the next goal is city collection.",
      "Only set city_quick_replies to true when the next goal is collect_city.",
      "Set handoff_ready to true only when the customer appears ready, the commercial checkpoints are covered, and the next step should be human handoff.",
      "If the current Rails-planned next goal is collect_phone, your reply_text must ask only for the phone number, next_goal must be collect_phone, request_phone must be true, request_city must be false, city_quick_replies must be false, and handoff_ready must be false.",
      "If the current Rails-planned next goal is collect_city, your reply_text must ask only for the city, next_goal must be collect_city, request_phone must be false, request_city must be true, and city_quick_replies should be true when city quick replies are enabled.",
      "Do not mention handoff, team takeover, order finalization, or that a human will continue unless the required checkpoints are complete and handoff_ready is true.",
      "Do not set phone value, city value, city status, or product-reference truth directly in JSON."
    ]
  }.freeze

  scope :active, -> { where(is_active: true) }

  validates :key, presence: true
  validates :key, uniqueness: { scope: :version }
  validates :version, numericality: { only_integer: true, greater_than: 0 }
  validate :profile_is_hash

  def profile
    value = self[:profile]
    value.is_a?(Hash) ? value.stringify_keys : {}
  end

  def effective_profile(defaults: DEFAULT_PROFILE)
    merged = defaults.deep_dup.deep_merge(profile)
    merged["max_context_messages"] = normalize_positive_integer(merged["max_context_messages"], fallback: 10)
    merged["response_format_rules"] = normalize_string_array(merged["response_format_rules"])
    merged["assistant_rules"] = normalize_string_array(merged["assistant_rules"])
    merged["fallback_reply_text"] = merged["fallback_reply_text"].to_s.presence || DEFAULT_PROFILE["fallback_reply_text"]
    merged["output_example"] = merged["output_example"].is_a?(Hash) ? merged["output_example"].deep_stringify_keys : DEFAULT_PROFILE["output_example"].deep_dup
    merged
  end

  private

  def profile_is_hash
    errors.add(:profile, "must be a JSON object") unless self[:profile].is_a?(Hash)
  end

  def normalize_positive_integer(value, fallback:)
    parsed = value.to_i
    parsed.positive? ? parsed : fallback
  end

  def normalize_string_array(value)
    Array(value).filter_map { |item| item.to_s.strip.presence }
  end
end
