module Conversations
  class IntentRouter
    KEYWORDS = {
      pricing_request: %w[price pricing cost quote quotation rate],
      stock_request: %w[stock available availability inventory],
      delivery_request: %w[delivery deliver shipped timeline eta when],
      financing_request: %w[finance financing installment emi loan],
      location_request: %w[location showroom visit address map],
      asks_human: %w[human agent sales rep salesperson representative call],
      complaint: %w[bad issue problem complaint upset disappointed frustrated angry],
      urgency: %w[urgent asap immediately today now quickly]
    }.freeze

    def initialize(message_text:, conversation:)
      @message_text = message_text.to_s.strip
      @conversation = conversation
    end

    def call
      return spam_result if spam?

      signals = build_signals
      intent = infer_intent(signals)
      score = calculate_score(signals, intent)

      {
        intent: intent.to_s,
        intent_score_delta: score,
        signals: signals
      }.with_indifferent_access
    end

    private

    attr_reader :message_text, :conversation

    def normalized_text
      @normalized_text ||= message_text.downcase
    end

    def spam?
      return true if message_text.blank?

      links = normalized_text.scan(%r{https?://}).size
      promo_words = %w[earn money crypto jackpot giveaway].count { |word| normalized_text.include?(word) }
      links > 1 || promo_words >= 2
    end

    def build_signals
      {
        asks_price: includes_any?(KEYWORDS[:pricing_request]),
        asks_stock: includes_any?(KEYWORDS[:stock_request]),
        asks_delivery: includes_any?(KEYWORDS[:delivery_request]),
        budget_mentioned: budget_mentioned?,
        asks_financing: includes_any?(KEYWORDS[:financing_request]),
        asks_location: includes_any?(KEYWORDS[:location_request]),
        asks_human: includes_any?(KEYWORDS[:asks_human]),
        complaint: includes_any?(KEYWORDS[:complaint]),
        urgency: includes_any?(KEYWORDS[:urgency]),
        repeated_detailed_questions: repeated_detailed_questions?
      }
    end

    def infer_intent(signals)
      return :asks_for_human if signals[:asks_human]
      return :complaint if signals[:complaint]
      return :high_intent_buyer if high_intent?(signals)
      return :pricing_request if signals[:asks_price]
      return :financing_request if signals[:asks_financing]
      return :location_showroom_request if signals[:asks_location]
      return :product_inquiry if signals.values_at(:asks_stock, :asks_delivery, :budget_mentioned).any?
      return :greeting if greeting?

      :faq
    end

    def calculate_score(signals, intent)
      score = 0
      score += 2 if signals[:asks_price]
      score += 2 if signals[:asks_stock]
      score += 2 if signals[:asks_delivery]
      score += 3 if signals[:budget_mentioned]
      score += 3 if signals[:asks_financing]
      score += 2 if signals[:asks_location]
      score += 5 if signals[:asks_human]
      score += 4 if signals[:complaint]
      score += 3 if signals[:urgency]
      score += 2 if signals[:repeated_detailed_questions]
      score += 3 if intent == :high_intent_buyer
      score
    end

    def high_intent?(signals)
      hot_signals = %i[asks_price asks_stock asks_delivery budget_mentioned asks_financing asks_location urgency]
      hot_signals.count { |key| signals[key] } >= 3
    end

    def includes_any?(keywords)
      keywords.any? { |word| normalized_text.include?(word) }
    end

    def greeting?
      normalized_text.match?(/\A(hi|hello|hey|aoa|assalam|salam)\b/)
    end

    def budget_mentioned?
      normalized_text.match?(/\b(budget|range|rs|pkr|lac|lakh|k|million|under|around)\b/) || normalized_text.match?(/\d{2,}/)
    end

    def repeated_detailed_questions?
      question_count = conversation.instagram_messages.customer_messages.where("created_at >= ?", 2.hours.ago).count
      question_count >= 2 && normalized_text.include?("?")
    end

    def spam_result
      { intent: "spam", intent_score_delta: 0, signals: { spam: true } }.with_indifferent_access
    end
  end
end
