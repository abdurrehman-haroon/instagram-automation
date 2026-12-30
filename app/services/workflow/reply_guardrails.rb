module Workflow
  class ReplyGuardrails
    class BlankReplyError < StandardError; end

    AVAILABILITY_REPLACEMENT = "Our team will confirm if it is available.".freeze
    GUARANTEED_AUTHENTIC = /\b(?:100%|guaranteed)\s+(authentic|original|genuine)\b/i
    # "The price is Rs 4,200", "it is priced at Rs 4,200", "it costs Rs 4,200".
    PRICE_CLAIM = /\b(?:price|rate)\s+(?:is|will be|=)\s*[^.?!]+|\b(?:priced|costs?)\b[^.?!]*\d[^.?!]*/i
    # Any amount of money: "Rs 6,200", "£45.00", "6200 rupees". Only the team gives prices, so an amount the business
    # never wrote is made up, however the sentence puts it.
    MONEY = /(?:£|₨|\b(?:rs|pkr|gbp)\b\.?)\s*\d[\d,]*(?:\.\d+)?|\b\d[\d,]*(?:\.\d+)?\s*(?:k|hazaa?r|thousand)?\s*(?:pounds?|rupees?|rup[ae]y\w*|pkr|gbp|روپے|پاؤنڈ)/i
    # Working out an advance ("60% of Rs 25,000 is Rs 15,000") or repeating a budget isn't giving a price.
    NOT_A_PRICE = /\b(?:advance|deliver\w*|charges?|budget|percent)\b|%/i
    PRICE_WORD = /\b(?:price|quote|qeemat|keemat)\b|قیمت/i
    PRICE_REPLACEMENTS = {
      "english" => "Our team will confirm the final price and send it to you.",
      "roman_urdu" => "Hamari team final price confirm kar ke aap ko bhej degi.",
      "urdu" => "ہماری ٹیم حتمی قیمت کی تصدیق کر کے آپ کو بھیج دے گی۔"
    }.freeze
    # "We have a range of wallets", "our best sellers are…", "we don't have wool gloves": only our posts show stock.
    # Things done ("we have noted your order", "we have delivered over 1,500 orders") are not stock.
    STOCK_CLAIM = /
      \bwe\s+(?:also\s+|currently\s+|do\s+)?(?:have|carry|stock|sell)\b(?!\s+(?:\w{3,}ed|been|seen|done|sent|got|given|taken)\b)
      |\bwe\s+(?:currently\s+)?(?:don['’]?t|do\s+not)\s+(?:have|carry|stock|sell)\b
      |\bbest[\s\-‐‑]?sell(?:ing|ers?)\b|\b(?:a|wide|great|huge|good|nice)\s+(?:range|selection|variety|collection)\s+of\b
    /ix
    STOCK_REPLACEMENT = "Our in-stock items are in our posts and highlights, and we can order from UK websites.".freeze
    # "I'll share some wallet images", "we'll send you pictures": the bot can't send any. Asking them for a photo is fine.
    PICTURE_PROMISE = /
      \b(?:I['’]?ll|I\s+will|we['’]?ll|we\s+will|let\s+me|I\s+can|we\s+can|I['’]?m\s+going\s+to)\b[^.?!]*
      \b(?:send|share|show)\w*\b[^.?!]*\b(?:pictures?|pics?|photos?|images?|videos?)\b
    /ix
    PICTURE_REPLACEMENT = "You can see our items in our posts and highlights.".freeze
    # A sentence with one of these claims is replaced whole, because cutting out only the claim leaves broken text.
    UNSAFE_CLAIMS = [
      [ STOCK_CLAIM, STOCK_REPLACEMENT ],
      [ PICTURE_PROMISE, PICTURE_REPLACEMENT ],
      [ /\b(?:it'?s|it is|this is|item is|product is)\s+(?:available|in stock|instock)\b/i, AVAILABILITY_REPLACEMENT ],
      [ /\b(?:available|in stock|instock)\s+(?:now|hai|he)\b/i, AVAILABILITY_REPLACEMENT ],
      [ GUARANTEED_AUTHENTIC, "Our team can share the sourcing details.".freeze ]
    ].freeze

    # "3-5 business days", "a few weeks", "24 hours", "2 se 3 din", "next day".
    COUNT = /(?:\d+|one|two|three|four|five|six|seven|eight|nine|ten|a few|few|a couple of|couple of|several|a|چند)/i
    UNIT = /(?:hours?|days?|weeks?|months?|ghant[ae]y?|din|haft[ae]y?|دن|ہفت[ہے]|گھنٹ[ہے])/i
    DURATION = /
      (?<![[:alnum:]\/_-])#{COUNT}(?:\s*(?:-|to|or|se|سے)\s*#{COUNT})?[\s-]*(?:business\s+|working\s+)?#{UNIT}(?![[:alnum:]])
      |\b(?:same|next)[\s-]day\b
    /ix
    TIMING_REPLACEMENT = "Our team will confirm the exact timing.".freeze
    # Ways to pay. One the business never wrote about is made up, such as cash on delivery where it isn't offered.
    PAYMENT_METHODS = [
      /\bcash\s+on\s+delivery\b|\bCOD\b|\bdelivery\s+(?:pe|par|per)\s+(?:cash|payment)\b/i,
      /\bjazz\s?cash\b/i,
      /\beasy\s?paisa\b/i,
      /\b(?:credit|debit)\s+cards?\b|\bcard\s+payments?\b/i,
      /\binstall?ments?\b|\bqist\w*\b|قسط/i
    ].freeze
    PAYMENT_REPLACEMENT = "Our team will confirm the payment options.".freeze
    # "The price is shown in our post", said of a post that gives no price.
    POST_PRICE_CLAIM = /\b(?:price|rate|qeemat|keemat)\b[^.?!]*\b(?:post|caption)\b|\b(?:post|caption)\b[^.?!]*\b(?:price|rate|qeemat|keemat)\b/i
    POST_PRICE_REPLACEMENT = "Our team will send you the price.".freeze
    DETAILS_REPLACEMENT = "Our team will confirm your delivery details.".freeze
    MAX_LENGTH = 320

    # approved_text is what the business wrote about itself. Only times and payment methods found there may be
    # promised. post_price is false when our post gives no price. withheld holds saved details the customer hasn't
    # confirmed in this visit, by name ("city" => "Lahore"): the reply must not use them.
    def initialize(reply_text:, approved_text: "", post_price: true, withheld: {}, language: nil)
      @reply_text = reply_text.to_s
      @approved_text = approved_text.to_s
      @post_price = post_price
      @withheld = withheld.compact_blank
      @price_replacement = PRICE_REPLACEMENTS.fetch(language.to_s, PRICE_REPLACEMENTS["english"])
    end

    def call
      text = reply_text.strip
      raise BlankReplyError, "Reply text is blank" if text.blank?
      # The dot of "Rs. 6,200" isn't the end of a sentence.
      text = text.gsub(/\b(Rs)\.\s*(?=\d)/i, '\1 ')
      text = limit_questions(text)
      text = remove_withheld_details(text)
      text = remove_unsafe_claims(text)
      text = remove_unapproved_times(text)
      text = text.gsub(/\s+/, " ").strip
      limit_length(text)
    end

    private

    attr_reader :approved_text, :post_price, :price_replacement, :reply_text, :withheld

    # More than one question: the reply ends after the first one.
    def limit_questions(text)
      first_idx = text.index("?")
      return text unless first_idx

      second_idx = text.index("?", first_idx + 1)
      return text unless second_idx

      text[0..first_idx]
    end

    # Drops whole sentences from the end, so the customer never gets a reply cut off mid-sentence.
    def limit_length(text)
      return text if text.length <= MAX_LENGTH

      kept = ""
      sentences(text).each do |sentence|
        candidate = [ kept, sentence ].compact_blank.join(" ")
        break if candidate.length > MAX_LENGTH

        kept = candidate
      end
      kept.presence || text.truncate(MAX_LENGTH, separator: " ")
    end

    # A price may stay when its amount is one the business wrote, such as the price in one of its posts.
    # When the business says its items are authentic, "100% authentic" just loses the "100%".
    def remove_unsafe_claims(text)
      text = text.gsub(GUARANTEED_AUTHENTIC, '\1') if approved_text.match?(/\bauthentic\b/i)
      kept = []
      sentences(text).each do |sentence|
        unsafe = UNSAFE_CLAIMS.find { |pattern, _| sentence.match?(pattern) }
        replacement = claim_replacement(sentence) || unsafe&.last || (price_replacement if made_up_price?(sentence))

        if replacement.nil?
          kept << sentence
        elsif kept.exclude?(replacement)
          kept << replacement
        end
      end
      kept.join(" ")
    end

    def claim_replacement(sentence)
      return POST_PRICE_REPLACEMENT if !post_price && sentence.match?(POST_PRICE_CLAIM)

      PAYMENT_REPLACEMENT if PAYMENT_METHODS.any? { |method| sentence.match?(method) && !approved_text.match?(method) }
    end

    # A city is cut out with its "to" or "in" ("delivery to Lahore takes" becomes "delivery takes"). A sentence
    # with the number or address is dropped.
    def remove_withheld_details(text)
      withheld.each do |name, value|
        pattern = /(?<![[:alnum:]])#{Regexp.escape(value.to_s.squish).gsub("\\ ", "\\s+")}(?![[:alnum:]])/i
        next unless text.match?(pattern)

        if name.to_s == "city"
          text = text.gsub(/(?:\s+\b(?:to|in|for|at)\b)?\s*#{pattern}(?:\s+\b(?:tak|mein|me|ko)\b)?/i, "")
        else
          kept = sentences(text).reject { |sentence| sentence.match?(pattern) }
          text = kept.any? ? kept.join(" ") : DETAILS_REPLACEMENT
        end
      end
      text.gsub(/\s+([.,!?؟])/, '\1')
    end

    def sentences(text)
      text.split(/(?<=[.?!؟۔])\s+/)
    end

    def made_up_price?(sentence)
      claim = sentence[PRICE_CLAIM]
      return true if claim && !approved_amount?(amounts_in(claim) | money_in(claim))

      money = money_in(sentence)
      return false if money.empty? || (sentence.match?(NOT_A_PRICE) && !sentence.match?(PRICE_WORD))

      !approved_amount?(money)
    end

    def approved_amount?(amounts)
      amounts.any? && (amounts - amounts_in(approved_text) - money_in(approved_text)).empty?
    end

    def amounts_in(text)
      text.scan(/\d[\d,]{2,}/).map { |amount| amount.delete(",").to_f }
    end

    def money_in(text)
      text.scan(MONEY).map { |amount| amount[/\d[\d,]*(?:\.\d+)?/].delete(",").to_f }
    end

    # Replaces the whole sentence, because cutting out only the number leaves broken text.
    def remove_unapproved_times(text)
      replaced = false
      kept = sentences(text).filter_map do |sentence|
        next sentence if (durations_in(sentence) - approved_durations).empty?
        next if replaced

        replaced = true
        TIMING_REPLACEMENT
      end
      kept.join(" ")
    end

    def approved_durations
      @approved_durations ||= durations_in(approved_text)
    end

    def durations_in(text)
      text.gsub(/[‐‑‒–—−]/, "-").scan(DURATION).map do |duration|
        duration.downcase.gsub(/\b(?:business|working)\b/, "").gsub(/\s*(?:-|\bto\b)\s*/, "-").squish
      end
    end
  end
end
