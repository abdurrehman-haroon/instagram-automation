class PromptProfile < ApplicationRecord
  # The rules every shop needs live in Ai::ReplyComposer. assistant_rules are extra ones added by the business.
  DEFAULT_PROFILE = {
    "max_context_messages" => 6,
    "fallback_reply_text" => "Thanks for your message. Please share the product link or exact item reference so we can assist.",
    "assistant_rules" => []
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
    merged["assistant_rules"] = normalize_string_array(merged["assistant_rules"])
    merged["fallback_reply_text"] = merged["fallback_reply_text"].to_s.presence || DEFAULT_PROFILE["fallback_reply_text"]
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
