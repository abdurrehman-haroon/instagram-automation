module Conversations
  class ReplyGuardrails
    def initialize(reply_text:)
      @reply_text = reply_text.to_s
    end

    def call
      text = reply_text.strip
      text = fallback_text if text.blank?
      text = limit_questions(text)
      text = text.gsub(/\s+/, " ").strip
      text.truncate(320)
    end

    private

    attr_reader :reply_text

    def fallback_text
      "Thanks for your message. A human sales rep can help with exact details."
    end

    def limit_questions(text)
      first_idx = text.index("?")
      return text unless first_idx

      second_idx = text.index("?", first_idx + 1)
      return text unless second_idx

      "#{text[0..first_idx]} Please share one detail so I can help better."
    end
  end
end
