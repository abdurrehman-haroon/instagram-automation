class InstagramAccountBusinessContent < ApplicationRecord
  DEFAULT_COOL_OFF_PERIOD_HOURS = 4

  belongs_to :instagram_account

  def profile
    value = self[:profile]
    value.is_a?(Hash) ? value.stringify_keys : {}
  end

  def faq_entries
    normalize_entries(self[:faq_entries])
  end

  def policy_entries
    normalize_entries(self[:policy_entries])
  end

  def cool_off_period_hours
    hours = profile["cool_off_period_hours"].to_i
    hours.positive? ? hours : DEFAULT_COOL_OFF_PERIOD_HOURS
  end

  private

  def normalize_entries(entries)
    Array(entries).filter_map do |entry|
      next unless entry.is_a?(Hash)

      entry.stringify_keys
    end
  end
end
