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
    value = profile["cool_off_period_hours"] || profile[:cool_off_period_hours]
    parsed = value.to_i
    parsed.positive? ? parsed : DEFAULT_COOL_OFF_PERIOD_HOURS
  end

  def summary
    [
      "Business name: #{profile['company_name']}",
      "Tone: #{profile['tone']}",
      "Description: #{profile['company_description']}",
      "Allowed claims: #{Array(profile['allowed_claims']).join(', ')}",
      "Disallowed claims: #{Array(profile['disallowed_claims']).join(', ')}"
    ].filter_map(&:presence).join("\n")
  end

  def match_faq_entry(query:)
    match_entry(entries: faq_entries, query: query)
  end

  def match_policy_entry(query:)
    match_entry(entries: policy_entries, query: query)
  end

  private

  def normalize_entries(entries)
    Array(entries).filter_map do |entry|
      next unless entry.is_a?(Hash)

      entry.stringify_keys
    end
  end

  def match_entry(entries:, query:)
    terms = query.to_s.downcase.scan(/[a-z0-9]+/).uniq
    matches = Array(entries).filter_map do |entry|
      haystack = [
        entry["title"],
        entry["answer"],
        Array(entry["keywords"]).join(" ")
      ].join(" ").downcase
      score = terms.count { |term| haystack.include?(term) }
      next if terms.any? && score.zero?

      [entry, score]
    end

    matches.max_by { |entry, score| [score, entry["title"].to_s.length] }&.first || Array(entries).first
  end
end
