module Comments
  class ReplyPlanner
    PRICE_KEYWORDS = %w[price priceplease priceplz pp quote cost rate rs pkr kitna kitni kitne قیمت ریٹ کتنا کتنی کتنے].freeze
    DELIVERY_KEYWORDS = %w[delivery deliver shipping ship dc charges shehar shehr ڈلیوری ڈیلیوری شپنگ چارجز شہر].freeze
    ORDER_KEYWORDS = %w[order custom available availability instock stock buy chahiye chahye آرڈر].freeze

    # Also common in compliments ("what a beauty", "kya baat hai"), so praise cancels them out.
    QUESTION_WORDS = %w[how which what when where kya kaise kaisay kese kesy kahan kidhar kab کیا کیسے کہاں کب].freeze
    PRAISE_KEYWORDS = [
      "nice", "great", "love", "loved", "lovely", "wow", "cool", "amazing", "beautiful", "beauty", "gorgeous",
      "stunning", "pretty", "perfect", "best", "elegant", "mashallah", "masha allah", "kya baat", "what a",
      "zabardast", "khoobsurat", "خوبصورت", "ماشاءاللہ", "ماشاء اللہ", "زبردست"
    ].freeze

    def initialize(comment_text:)
      @comment_text = comment_text.to_s
    end

    def call
      text = normalize(comment_text)
      return plan_skip("blank") if text.blank?

      return plan_skip("non_question_comment") unless question_like?(text)

      {
        "should_reply" => true,
        "reply_text" => reply_text_for(text),
        "topic" => topic_for(text),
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
      return true if text.match?(/[?؟]/)
      return true if mentions?(text, PRICE_KEYWORDS + DELIVERY_KEYWORDS + ORDER_KEYWORDS)

      mentions?(text, QUESTION_WORDS) && !mentions?(text, PRAISE_KEYWORDS)
    end

    # Whole words only, so "pp" does not match "happy". Allows plurals and stretched endings ("prices", "priceee").
    def mentions?(text, keywords)
      keywords.any? do |keyword|
        text.match?(/(?<![[:alpha:]])#{Regexp.escape(keyword)}#{Regexp.escape(keyword[-1])}*s?(?![[:alpha:]])/i)
      end
    end

    def topic_for(text)
      return "delivery" if mentions?(text, DELIVERY_KEYWORDS)
      return "the price" if mentions?(text, PRICE_KEYWORDS)

      "an item"
    end

    def reply_text_for(text)
      if mentions?(text, DELIVERY_KEYWORDS)
        "Hi! Please DM us your city + the product link (UK link for custom orders) or the exact IG post/story reference, and we’ll guide you properly."
      elsif mentions?(text, PRICE_KEYWORDS)
        "Hi! Please DM us the product link (UK link for custom orders) or the exact IG post/story reference, plus size/variation, and we’ll guide you."
      else
        "Hi! Please DM us the product link (UK link for custom orders) or the exact IG post/story reference, and we’ll help you from there."
      end
    end
  end
end
