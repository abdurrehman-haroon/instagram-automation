module Messaging
  class HumanEscalationDetector
    KEYWORDS = [
      "human",
      "agent",
      "support",
      "representative",
      "talk to person",
      "talk to a person",
      "real person",
      "admin",
      "help from person",
      "insaan",
      "banda",
      "banday se baat",
      "bande se baat",
      "admin se baat",
      "support se baat",
      "agent se baat",
      "real banda",
      "kisi se baat",
      "person se baat",
      "madad chahiye",
      "help chahiye",
      "koi banda",
      "kisi bande se"
    ].freeze

    def self.matches?(text)
      new.matches?(text)
    end

    def matches?(text)
      normalized = normalize(text)
      return false if normalized.blank?

      KEYWORDS.any? { |keyword| keyword_matches?(normalized, keyword) }
    end

    private

    def normalize(text)
      text.to_s.downcase.squish
    end

    def keyword_matches?(text, keyword)
      normalized_keyword = normalize(keyword)
      return false if normalized_keyword.blank?

      if normalized_keyword.match?(/\A[a-z0-9 ]+\z/)
        text.match?(/(?:\A|[^a-z0-9])#{Regexp.escape(normalized_keyword)}(?:\z|[^a-z0-9])/)
      else
        text.include?(normalized_keyword)
      end
    end
  end
end
