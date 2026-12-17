module Workflow
  # The model sometimes breaks two rules its prompt already gives, about 2 times in 3 on some models:
  # it reads "price?" or "do you have it?" as wanting to buy, and the city in "do you deliver to Lahore?" as
  # the customer's own.
  # Both decide the lead, so the customer's own words are checked here.
  class FactsCheck
    PRICE_QUESTION = /\b(?:price|prices|how much|cost|rate|kitne|kitna|kitni|qeemat|keemat)\b|قیمت|کتنے|کتنا/i
    AVAILABILITY_QUESTION = /\b(?:do you have|have you got|do you sell|can you get|available|milega|milegi|mil jayega|mil jayegi|mil sakta|mil sakti)\b|ملے گا|ملے گی|دستیاب/i
    WANTS = /\b(?:want|wanna|need|order|buy|book|take|chahiye|chahye|chaiye|lena|leni|lun|mangwa\w*)\b|چاہیے|لینا|لوں|آرڈر|منگوا/i
    DELIVERY = /\bdeliver\w*\b|ڈیلیوری/i
    # Fields that may be empty, which models sometimes fill with the word "null" instead.
    EMPTY_WORDS = /\A(?:null|none|n\/a)?\z/i
    NULLABLE = %w[city address size photo_item photo_price photo_currency new_item image_description].freeze
    # How a reply names the detail it asks for. The model sometimes reports asking for one its reply never mentions.
    ASKED_WORDS = {
      "phone" => /\b(?:number|whatsapp|nambar|phone)\b|نمبر|واٹس/i,
      "city" => /\b(?:city|cities|shehar|sheher|shahar)\b|شہر/i,
      "address" => /\b(?:address|pata)\b|ایڈریس|پتہ|پتا/i
    }.freeze
    POUNDS = /£\s?(\d{1,5}(?:,\d{3})*(?:\.\d{2})?)/
    OWN_CITY = /\b(?:i live|i'm in|i am in|i'm from|i am from|my city|my address|rehta|rehti|rehte|se hoon|se hun)\b|رہتا|رہتی/i

    def initialize(facts:, batch:, reply_text: nil)
      @facts = facts
      @reply_text = reply_text.to_s
      @text = Array(batch.messages).filter_map(&:customer_text).join(" ")
    end

    def call
      NULLABLE.each { |key| facts[key] = nil if facts[key].is_a?(String) && facts[key].strip.match?(EMPTY_WORDS) }
      price_from_reply
      asked_in_reply
      return facts if text.blank?

      # A price or stock question is not an order, whichever field the model put its guess in.
      if only_asks?
        facts["wants_to_buy"] = "unclear" if facts["wants_to_buy"] == "yes"
        facts["wants_items"] = []
      end
      facts["city"] = nil if facts["city"].present? && city_only_in_delivery_question?
      # Only what these messages say: a city or address from the history or summary may be out of date, and the
      # bot asks "same as last time?" for saved ones instead.
      facts["city"] = nil if facts["city"].present? && !in_text?(facts["city"])
      facts["address"] = nil if facts["address"].present? && !address_in_text?(facts["address"])
      facts
    end

    private

    attr_reader :facts, :reply_text, :text

    # A detail counts as asked only if the reply mentions it: city buttons under "would you like to order?" make no sense.
    def asked_in_reply
      words = ASKED_WORDS[facts["asked"]]
      facts["asked"] = "none" if words && !reply_text.match?(words)
    end

    # The photo model named the item and wrote its price in the reply, but left photo_price empty.
    # One pound price in the reply is that price; with more than one we can't tell which.
    def price_from_reply
      return if facts["photo_item"].blank? || facts["photo_price"].present?

      amounts = reply_text.scan(POUNDS).flatten.map { |amount| amount.delete(",") }.uniq
      return unless amounts.one?

      facts["photo_price"] = amounts.first
      facts["photo_currency"] = "GBP"
    end

    def only_asks?
      (text.match?(PRICE_QUESTION) || text.match?(AVAILABILITY_QUESTION)) && !text.match?(WANTS)
    end

    # Urdu script is reported in English, so only Latin-letter messages can be compared. "pindi" names Rawalpindi.
    def in_text?(value)
      value = value.downcase
      text.match?(/\p{Arabic}/) || text.downcase.include?(value) || text.downcase.scan(/[[:alpha:]]{4,}/).any? { |word| value.include?(word) }
    end

    # Most of the address's words are in the messages: the model may tidy it, but not invent it.
    def address_in_text?(address)
      return true if text.match?(/\p{Arabic}/)

      words = address.downcase.scan(/[[:alnum:]]{3,}/).uniq
      words.empty? || words.count { |word| text.downcase.include?(word) } * 2 >= words.size
    end

    def city_only_in_delivery_question?
      text.match?(DELIVERY) && !text.match?(OWN_CITY)
    end
  end
end
