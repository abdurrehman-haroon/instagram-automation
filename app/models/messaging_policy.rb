class MessagingPolicy < ApplicationRecord
  SEND_MODES = %w[live dry_run].freeze
  DEFAULT_POLICY = {
    "coalesce_seconds" => 0.5,
    "default_send_mode" => "live",
    "record_llm_metadata" => true,
    "include_quick_reply_titles" => true,
    "comment_private_replies" => true
  }.freeze

  scope :active, -> { where(is_active: true) }

  validates :key, presence: true
  validates :key, uniqueness: { scope: :version }
  validates :version, numericality: { only_integer: true, greater_than: 0 }
  validate :policy_is_hash

  def policy
    value = self[:policy]
    value.is_a?(Hash) ? value.stringify_keys : {}
  end

  def effective_policy(defaults: DEFAULT_POLICY)
    merged = defaults.deep_dup.deep_merge(policy)
    merged["coalesce_seconds"] = normalize_positive_number(merged["coalesce_seconds"], fallback: 0.5)
    merged["default_send_mode"] = SEND_MODES.include?(merged["default_send_mode"].to_s) ? merged["default_send_mode"].to_s : "live"
    merged["record_llm_metadata"] = ActiveModel::Type::Boolean.new.cast(merged["record_llm_metadata"])
    merged["include_quick_reply_titles"] = ActiveModel::Type::Boolean.new.cast(merged["include_quick_reply_titles"])
    merged["comment_private_replies"] = ActiveModel::Type::Boolean.new.cast(merged["comment_private_replies"])
    merged
  end

  private

  def policy_is_hash
    errors.add(:policy, "must be a JSON object") unless self[:policy].is_a?(Hash)
  end

  def normalize_positive_number(value, fallback:)
    parsed = value.to_f
    parsed.positive? ? parsed : fallback
  end
end
