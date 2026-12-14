class PromptProfile < ApplicationRecord
  DEFAULT_PROFILE = {
    "max_context_messages" => 8,
    "fallback_reply_text" => "Thanks for your message. Please share the product link or exact item reference so we can assist.",
    "output_example" => {
      "reply_text" => "Please share the product link for custom orders or the exact item/post reference from our page.",
      "extracted_facts" => {
        "intent" => "unclear",
        "faq_topic" => nil,
        "product_reference_type" => "none",
        "product_reference_value" => nil,
        "size" => nil,
        "city" => nil,
        "phone" => nil,
        "customer_ready_for_followup" => false
      },
    },
    "response_format_rules" => [
      "Return exactly one raw JSON object.",
      "Do not wrap the JSON in markdown fences.",
      "Do not add prose before or after the JSON.",
      "Do not include any keys other than the required schema keys.",
      "Put customer-facing text only in reply_text.",
      "If uncertain, return conservative extracted_facts and ask for clear item reference."
    ],
    "assistant_rules" => [
      "Keep reply text concise and natural.",
      "Answer only from provided business context when giving factual business answers.",
      "If customer sends image-only or unclear product mention, ask for product link for custom orders or exact post/highlight/item reference from our Instagram page.",
      "Size, colour, ML, quantity, model, and variation are optional product-specific details. Ask for them only when the customer mentions them, the product reference clearly needs them, or business context says they are needed.",
      "If it is unclear whether size or variation applies, do not ask the customer for it; let the human team confirm any needed options after the product reference is shared.",
      "Do not claim stock checks, product identification from image, or final availability confirmation.",
      "Do not invent price, delivery, or sourcing facts."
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
