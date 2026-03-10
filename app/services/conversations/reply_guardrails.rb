module Conversations
  class ReplyGuardrails
    def initialize(reply_text:, business_context:)
      @reply_text = reply_text.to_s
      @business_context = business_context
    end

    def call
      text = reply_text.strip
      text = fallback_text if text.blank?
      text = limit_questions(text)
      text = text.gsub(/\s+/, " ").strip
      text = text.truncate(320)
      text
    end

    private

    attr_reader :reply_text, :business_context

    def fallback_text
      if business_context.company_description.present?
        "Thanks for your message. A sales specialist can share exact details shortly."
      else
        "Thanks for your message. A human sales rep can help with exact details."
      end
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
