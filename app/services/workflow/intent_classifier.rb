module Workflow
  class IntentClassifier
    PRODUCT_KEYWORDS = %w[
      price pricing quote quoted cost item product order custom available availability stock size variation
      color colour link send
    ].freeze
    FAQ_KEYWORDS = %w[
      delivery shipping sourcing authentic authenticity original reviews review process how policy customs duty charges
      return exchange timeline
    ].freeze
    GREETING_KEYWORDS = %w[hi hello hey salam assalamualaikum].freeze
    LOW_INTENT_KEYWORDS = %w[thanks thankyou thank you later browsing browse okay ok will get back].freeze
    BUYER_INTENT_KEYWORDS = %w[buy order confirm proceed checkout final done book].freeze
    STRONG_BUYER_INTENT_PHRASES = [
      "i want to order", "want to order", "confirm order", "confirm this order",
      "i want to proceed", "want to proceed", "next step", "what is the next step",
      "kr dein order", "kar dein order", "proceed with this", "place order"
    ].freeze
    WEAK_BUYER_INTENT_PHRASES = [
      "price", "pp", "available", "still available", "quote", "can i know the price"
    ].freeze
    REFERENCE_WEAK_HINTS = %w[this that same one item article pp yeh ye woh wo].freeze
    PRODUCT_REFERENCE_TYPES = %w[external_link instagram_reference text_reference image_only none].freeze

    def initialize(batch:)
      @batch = batch
    end

    def call
      {
        "primary_kind" => primary_kind,
        "secondary_kinds" => secondary_kinds,
        "product_reference_type" => product_reference_type,
        "signals" => {
          "product_signal" => product_signal?,
          "faq_signal" => faq_signal?,
          "greeting_signal" => greeting_signal?,
          "image_only" => image_only?,
          "link_present" => link_present?,
          "link_uk_suitable" => link_uk_suitable,
          "instagram_context_present" => instagram_context_present?,
          "reference_clarity" => reference_clarity,
          "mixed_faq_and_product" => mixed_faq_and_product?,
          "custom_order_path" => custom_order_path?,
          "instagram_item_path" => instagram_item_path?,
          "low_intent" => low_intent?,
          "buyer_intent" => buyer_intent?,
          "buyer_intent_strength" => buyer_intent_strength
        }
      }
    end

    private

    attr_reader :batch

    def primary_kind
      return "product_intake" if product_signal?
      return "faq" if faq_signal?
      return "unclear" if greeting_signal?

      "unclear"
    end

    def secondary_kinds
      kinds = []
      kinds << "faq" if product_signal? && faq_signal?
      kinds << "product_intake" if faq_signal? && product_signal?
      kinds.uniq
    end

    def product_reference_type
      return "external_link" if batch.external_product_links.any?
      return "instagram_reference" if batch.shared_content.any?
      return "image_only" if image_only?
      return "text_reference" if text_reference?

      "none"
    end

    def product_signal?
      return true if %w[external_link instagram_reference text_reference image_only].include?(product_reference_type)

      keyword_match?(PRODUCT_KEYWORDS)
    end

    def faq_signal?
      keyword_match?(FAQ_KEYWORDS)
    end

    def greeting_signal?
      keyword_match?(GREETING_KEYWORDS)
    end

    def low_intent?
      keyword_match?(LOW_INTENT_KEYWORDS)
    end

    def buyer_intent?
      keyword_match?(BUYER_INTENT_KEYWORDS)
    end

    def custom_order_path?
      link_present?
    end

    def instagram_item_path?
      instagram_context_present?
    end

    def text_reference?
      text = latest_text
      return false if text.blank?

      keyword_match?(%w[this that same one item article]) || text.split.size >= 3
    end

    def image_only?
      payload = batch.latest_message&.payload || {}
      message_payload = payload["message"].is_a?(Hash) ? payload["message"] : {}
      attachments = Array(message_payload["attachments"])
      has_image = attachments.any? { |attachment| attachment.to_s.downcase.include?("image") || attachment.dig("type").to_s.downcase == "image" }
      has_text = latest_text.present?
      has_image && !has_text
    end

    def keyword_match?(keywords)
      text = latest_text
      return false if text.blank?

      haystack = text.downcase
      keywords.any? { |keyword| haystack.include?(keyword) }
    end

    def link_present?
      batch.external_product_links.any?
    end

    def link_uk_suitable
      return "unknown" unless link_present?

      Workflow::LinkQualityEvaluator.signal_for(batch.external_product_links)
    end

    def instagram_context_present?
      return true if batch.shared_content.any?

      payload = batch.latest_message&.payload || {}
      message_payload = payload["message"].is_a?(Hash) ? payload["message"] : {}
      return true if message_payload["reply_to"].present?
      return true if message_payload["story"].present?

      keyword_match?(%w[story highlight post])
    end

    def mixed_faq_and_product?
      faq_signal? && product_signal?
    end

    def reference_clarity
      return "none" if product_reference_type == "none"
      return "weak" if product_reference_type == "image_only"
      return "usable" if product_reference_type == "external_link" && link_uk_suitable == true
      return "weak" if product_reference_type == "external_link"
      return instagram_context_present? ? "usable" : "weak" if product_reference_type == "instagram_reference"
      return usable_text_reference?(latest_text) ? "usable" : "weak" if product_reference_type == "text_reference"

      "none"
    end

    def buyer_intent_strength
      return "strong" if strong_buyer_intent?
      return "weak" if weak_buyer_intent?

      "none"
    end

    def strong_buyer_intent?
      text = latest_text.downcase
      return true if STRONG_BUYER_INTENT_PHRASES.any? { |phrase| text.include?(phrase) }
      return true if includes_phone?(text) || includes_city?(text)

      false
    end

    def weak_buyer_intent?
      text = latest_text.downcase
      return true if WEAK_BUYER_INTENT_PHRASES.any? { |phrase| text.include?(phrase) }
      return true if buyer_intent?

      false
    end

    def usable_text_reference?(text)
      normalized = text.to_s.squish.downcase
      return false if normalized.blank?
      return false if REFERENCE_WEAK_HINTS.include?(normalized)

      normalized.length >= 8
    end

    def includes_phone?(text)
      text.gsub(/\D/, "").match?(/(?:^|[^0-9])(92)?3\d{9}(?:$|[^0-9])/)
    end

    def includes_city?(text)
      %w[karachi lahore islamabad rawalpindi faisalabad multan peshawar gujranwala sialkot hyderabad quetta].any? { |city| text.include?(city) }
    end

    def latest_text
      batch.latest_message&.content.to_s.strip
    end
  end
end
