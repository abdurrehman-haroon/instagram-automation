module Workflow
  class CommentReplyPlanner
    QUESTION_KEYWORDS = [
      "price", "pp", "quote", "cost", "rate", "rs", "pkr",
      "delivery", "deliver", "shipping", "ship", "dc", "charges",
      "how", "which", "what", "when", "where",
      "order", "custom", "available", "instock", "stock",
      "kya", "kaise", "kaisay", "kese", "kesy", "kahan", "kidhar", "kab",
      "kitna", "kitni", "kitne", "shehar", "shehr",
      "کیا", "کیسے", "کہاں", "کب", "کتنا", "کتنی", "کتنے", "شہر",
      "ڈلیوری", "ڈیلیوری", "شپنگ", "چارجز", "قیمت", "ریٹ", "آرڈر"
    ].freeze

    CLOSE_ONLY_KEYWORDS = [
      "nice", "great", "love", "wow", "cool", "amazing",
      "🔥", "❤️", "😍", "👍",
      "shukriya", "shukria", "thanks", "thank you", "thx",
      "theek", "acha", "ok", "okay", "bye", "allah hafiz",
      "شکریہ", "ٹھیک", "اچھا", "بعدمیں"
    ].freeze

    def initialize(comment_text:)
      @comment_text = comment_text.to_s
    end

    def call
      text = normalize(comment_text)
      return plan_skip("blank") if text.blank?

      should_reply = question_like?(text)
      return plan_skip("non_question_comment") unless should_reply

      {
        "should_reply" => true,
        "reply_text" => reply_text_for(text),
        "reason" => "question_like"
      }
    end

    private

    attr_reader :comment_text

    def normalize(text)
      text.to_s.strip
    end

    def plan_skip(reason)
      {
        "should_reply" => false,
        "reply_text" => nil,
        "reason" => reason
      }
    end

    def question_like?(text)
      return true if text.include?("?")

      lowered = text.downcase
      return false if close_only?(lowered)

      QUESTION_KEYWORDS.any? { |keyword| lowered.include?(keyword.downcase) }
    end

    def close_only?(lowered)
      return true if CLOSE_ONLY_KEYWORDS.any? { |keyword| lowered.include?(keyword.downcase) }

      # Emoji-only / very short praise
      lowered.gsub(/[[:punct:]\s]/, "").length <= 3
    end

    def reply_text_for(text)
      lowered = text.downcase
      if lowered.include?("delivery") || lowered.include?("shipping") || lowered.include?("dc") || lowered.include?("charges") || lowered.include?("ڈلیوری") || lowered.include?("چارجز")
        "Hi! Please DM us your city + the product link (UK link for custom orders) or the exact IG post/story reference, and we’ll guide you properly."
      elsif lowered.include?("price") || lowered.include?("pp") || lowered.include?("quote") || lowered.include?("cost") || lowered.include?("rate") || lowered.include?("قیمت") || lowered.include?("ریٹ")
        "Hi! Please DM us the product link (UK link for custom orders) or the exact IG post/story reference, plus size/variation, and we’ll guide you."
      else
        "Hi! Please DM us the product link (UK link for custom orders) or the exact IG post/story reference, and we’ll help you from there."
      end
    end
  end
end

