module Dms
  # Friends and family write to the same account as customers. When the AI says a message is personal, the bot stays quiet
  # and the team is asked. A silent bot loses a customer, so anything about an item or order is always answered.
  class PersonalChat
    SHOP_TOPICS = %w[browsing pictures frustrated].freeze

    def initialize(conversation:, batch:, facts:, items:, details:)
      @conversation = conversation
      @batch = batch
      @facts = facts
      @items = items
      @details = details
    end

    def call
      contact = conversation.instagram_contact
      return false if contact.kind == "customer" || about_shopping? || conversation.leads.exists?
      return true if facts["topic"] == "personal"

      # The owner has only shared reels here: a reaction or small talk is personal too, but a question may be a customer's.
      contact.maybe_personal? && (facts["topic"] == "off_topic" || !text.match?(/[?؟]/))
    end

    private

    attr_reader :batch, :conversation, :details, :facts, :items

    def about_shopping?
      facts["wants_to_buy"] == "yes" || facts["existing_order"] || facts["wants_human"] || facts["other_page"] || facts["photo_product"] ||
        facts["topic"].in?(SHOP_TOPICS) || facts.values_at("new_items", "wants_items", "city", "address").any?(&:present?) ||
        batch.external_product_links.present? || details["phone_number"].present? || our_post?
    end

    # A post of ours counts as an item; a reel from another page doesn't.
    def our_post?
      items.any?
    end

    def text
      batch.messages.filter_map(&:customer_text).join(" ")
    end
  end
end
