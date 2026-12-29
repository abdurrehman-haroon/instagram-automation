module Dms
  # A picture doesn't tell the team where to buy an item, so every product picture is answered with a request for its
  # UK link too. Added in code, since the AI would sometimes forget it.
  class UkLinkRequest
    TEXTS = {
      "english" => "Please also send the UK website link for this item, so our team can order the exact one.",
      "roman_urdu" => "Please is item ka UK website link bhi bhej dein, taake hamari team bilkul yehi item order kar sake.",
      "urdu" => "براہ کرم اس آئٹم کا UK ویب سائٹ لنک بھی بھیج دیں، تاکہ ہماری ٹیم بالکل یہی آئٹم آرڈر کر سکے۔"
    }.freeze
    ALREADY_ASKED = /[^.?!؟۔\n]*(?:\blink\b|لنک)[^.?!؟۔\n]*/i
    SEND_WORDS = /\b(?:send|share|provide|paste|bhej\w*|dein|de dein)\b|بھیج|شیئر/i

    def initialize(facts:, batch:, items:)
      @facts = facts
      @batch = batch
      @items = items
    end

    # nil when no link is needed, or when the reply asks for one itself.
    def call(reply_text:)
      return unless needed?
      return if reply_text.to_s.scan(ALREADY_ASKED).any? { |sentence| sentence.match?(SEND_WORDS) }

      TEXTS.fetch(facts["language"].to_s, TEXTS["english"])
    end

    private

    attr_reader :batch, :facts, :items

    def needed?
      return false if batch.image_urls.blank? || batch.external_product_links.present? || facts["inappropriate"]
      # A price in rupees is from one of our own posts, which has no UK link.
      return false if facts["photo_currency"] == "PKR"
      # The screenshot we asked for, because the link they sent showed no price.
      return false if items.link_awaiting_screenshot(facts)

      return true if facts["photo_product"] || facts["photo_item"].present?

      # No model could read the picture, but the words are about an item.
      facts["photo_product"].nil? && (facts["wants_to_buy"] == "yes" || asks_about_item?)
    end

    def asks_about_item?
      text = batch.messages.filter_map(&:customer_text).join(" ")
      text.match?(Workflow::FactsCheck::PRICE_QUESTION) || text.match?(Workflow::FactsCheck::AVAILABILITY_QUESTION)
    end
  end
end
