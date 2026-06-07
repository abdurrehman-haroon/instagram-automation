module Workflow
  class ReplyGuardrails
    class BlankReplyError < StandardError; end

    UNSAFE_REPLACEMENTS = [
      [ /\b(?:it'?s|it is|this is|item is|product is)\s+(?:available|in stock|instock)\b/i, "our team can confirm availability" ],
      [ /\b(?:available|in stock|instock)\s+(?:now|hai|he)\b/i, "availability can be confirmed by our team" ],
      [ /\b(?:100%|guaranteed)\s+(?:authentic|original|genuine)\b/i, "sourcing details can be confirmed by our team" ],
      [ /\bdelivery\s+(?:will\s+)?(?:takes?|is|in)\s+\d+\s*(?:days?|weeks?)\b/i, "delivery timing depends on the order and will be confirmed by our team" ],
      [ /\b(?:price|rate)\s+(?:is|will be|=)\s*[^.?!]+/i, "final price will be confirmed by our team" ]
    ].freeze

    def initialize(reply_text:)
      @reply_text = reply_text.to_s
    end

    def call
      text = reply_text.strip
      raise BlankReplyError, "Reply text is blank" if text.blank?
      text = limit_questions(text)
      text = remove_unsafe_claims(text)
      text = text.gsub(/\s+/, " ").strip
      text.truncate(320)
    end

    private

    attr_reader :reply_text

    def limit_questions(text)
      first_idx = text.index("?")
      return text unless first_idx

      second_idx = text.index("?", first_idx + 1)
      return text unless second_idx

      "#{text[0..first_idx]} Please share one detail so I can help better."
    end

    def remove_unsafe_claims(text)
      UNSAFE_REPLACEMENTS.reduce(text) do |body, (pattern, replacement)|
        body.gsub(pattern, replacement)
      end
    end
  end
end
