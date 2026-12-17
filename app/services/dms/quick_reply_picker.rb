module Dms
  # Picks the buttons to show under a reply. The rules live here; the buttons themselves are DmQuickReply rows.
  class QuickReplyPicker
    PRODUCT_MOMENT_ASKS = [ nil, "phone", "city", "address" ].freeze

    # How a reply names the city when it asks for the number and city together.
    CITY_WORDS = Workflow::FactsCheck::ASKED_WORDS.fetch("city")

    def initialize(conversation:, batch:, state:, lead:, reply_text: "")
      @conversation = conversation
      @batch = batch
      @state = state
      @lead = lead
      @reply_text = reply_text.to_s
    end

    # Instagram's quick_replies, or nil for none.
    def call
      return unless DmSetting.current.quick_replies_enabled
      return if conversation.handoff_active? || state["inappropriate_quiet"]

      moment = pick_moment
      return if moment.nil?

      language = state["language"].presence_in(DmQuickReply::LANGUAGES) || "english"
      DmQuickReply.shown_at(moment).map { |button| button.to_instagram(language) }.presence
    end

    private

    attr_reader :batch, :conversation, :lead, :reply_text, :state

    # A post or link just arrived and the customer hasn't said they want it: the product buttons. The reply may ask
    # for their details too, which "I want this" answers, but not something else such as the size.
    # Otherwise, the reply asked whether to use the saved details, or for the city, alone or with the number
    # (the model is only allowed to while asking is still allowed). After "Other city" they type it: no buttons.
    def pick_moment
      wants_an_item = lead.present? && lead.customer_items.any?(&:wants?)
      return "product_shared" if product_just_shared? && !wants_an_item && PRODUCT_MOMENT_ASKS.include?(state["last_asked"])
      return "confirm_details" if state["last_asked"] == "confirm"
      return if Dms::QuickReplyAction.button_for(batch)&.action == "type_city"

      contact = conversation.instagram_contact
      city_still_needed = contact.city.blank? && state["refused"].exclude?("city")
      asks_city = state["last_asked"] == "city" || (state["last_asked"] == "phone" && reply_text.match?(CITY_WORDS))
      return "ask_city" if asks_city && city_still_needed

      nil
    end

    # A reply to a message is not a product, and neither is a contact card.
    def product_just_shared?
      shared = batch.shared_content.to_a.any? { |content| Leads::TurnItems::SHARED_TYPES.include?(content.to_h.stringify_keys["content_type"].to_s) }
      shared || batch.external_product_links.to_a.any?
    end
  end
end
