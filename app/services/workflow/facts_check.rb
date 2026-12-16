module Workflow
  # The model sometimes breaks two rules its prompt already gives, about 2 times in 3 on some models:
  # it reads "price?" as wanting to buy, and the city in "do you deliver to Lahore?" as the customer's own.
  # Both decide the lead, so the customer's own words are checked here.
  class FactsCheck
    PRICE_QUESTION = /\b(?:price|prices|how much|cost|rate|kitne|kitna|kitni|qeemat|keemat)\b|قیمت|کتنے|کتنا/i
    WANTS = /\b(?:want|wanna|need|order|buy|book|take|chahiye|chahye|chaiye|lena|leni|lun|mangwa\w*)\b|چاہیے|لینا|لوں|آرڈر|منگوا/i
    DELIVERY = /\bdeliver\w*\b|ڈیلیوری/i
    OWN_CITY = /\b(?:i live|i'm in|i am in|i'm from|i am from|my city|my address|rehta|rehti|rehte|se hoon|se hun)\b|رہتا|رہتی/i

    def initialize(facts:, batch:)
      @facts = facts
      @text = Array(batch.messages).filter_map(&:customer_text).join(" ")
    end

    def call
      return facts if text.blank?

      facts["wants_to_buy"] = "unclear" if facts["wants_to_buy"] == "yes" && only_asks_price?
      facts["city"] = nil if facts["city"].present? && city_only_in_delivery_question?
      facts
    end

    private

    attr_reader :facts, :text

    def only_asks_price?
      text.match?(PRICE_QUESTION) && !text.match?(WANTS)
    end

    def city_only_in_delivery_question?
      text.match?(DELIVERY) && !text.match?(OWN_CITY)
    end
  end
end
