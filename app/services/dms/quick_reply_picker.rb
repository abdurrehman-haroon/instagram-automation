module Dms
  # Picks the buttons to show under a reply. The rules live here; the buttons themselves are DmQuickReply rows.
  class QuickReplyPicker
    def initialize(conversation:, batch:, state:, lead:)
      @conversation = conversation
      @batch = batch
      @state = state
      @lead = lead
    end

    # Instagram's quick_replies, or nil for none.
    def call
      return unless DmSetting.current.quick_replies_enabled
      return if conversation.handoff_active? || state["inappropriate_quiet"]

      moment = self.moment
      return if moment.nil?

      language = state["language"].presence_in(DmQuickReply::LANGUAGES) || "english"
      DmQuickReply.shown_at(moment).map { |button| button.to_instagram(language) }.presence
    end

    private

    attr_reader :batch, :conversation, :lead, :state

    # The reply asked for the city (the model is only allowed to while asking is still allowed).
    # Otherwise, a post or link just arrived, the customer hasn't said they want it, and the reply asks nothing else.
    def moment
      return "ask_city" if state["last_asked"] == "city" && city_still_needed?
      return "product_shared" if product_just_shared? && !wants_an_item? && state["last_asked"].nil?

      nil
    end

    def city_still_needed?
      conversation.instagram_contact.city.blank? && state["refused"].exclude?("city")
    end

    def wants_an_item?
      lead.present? && lead.customer_items.any?(&:wants?)
    end

    def product_just_shared?
      batch.shared_content.to_a.any? || batch.external_product_links.to_a.any?
    end
  end
end
