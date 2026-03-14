module Conversations
  class StateUpdater
    ACTIVE_DISPOSITION_MAP = {
      "greeting" => "greeting",
      "faq" => "faq",
      "product_inquiry" => "product_inquiry",
      "pricing_request" => "pricing_request",
      "financing_request" => "financing_request",
      "location_showroom_request" => "location_request",
      "asks_for_human" => "human_request",
      "high_intent_buyer" => "product_inquiry",
      "complaint" => "complaint"
    }.freeze

    def initialize(conversation:, inbound_message:, llm_result:)
      @conversation = conversation
      @inbound_message = inbound_message
      @llm_result = llm_result
    end

    def call
      update_conversation!
    end

    private

    attr_reader :conversation, :inbound_message, :llm_result

    def update_conversation!
      target_status_slug = llm_result["intent"] == "spam" ? "closed" : "active"
      target_status = InstagramConversation.status_by_slug!(target_status_slug)
      target_disposition = disposition_for_intent(status: target_status, intent: llm_result["intent"])

      attributes = {
        last_message_at: inbound_message.received_at || inbound_message.created_at
      }
      attributes[:status] = target_status if target_status.present?
      attributes[:disposition] = target_disposition if target_disposition.present? || target_status&.requires_disposition? == false

      conversation.update!(attributes)
    end

    def disposition_for_intent(status:, intent:)
      return nil unless status
      return status.dispositions.active.find_by(slug: "spam") if status.slug == "closed" && intent == "spam"
      return nil if status.slug != "active"

      slug = ACTIVE_DISPOSITION_MAP.fetch(intent.to_s, "general")
      status.dispositions.active.find_by(slug: slug) || status.dispositions.active.find_by(slug: "general")
    end

  end
end
