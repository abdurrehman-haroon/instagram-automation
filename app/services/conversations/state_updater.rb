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
      target_disposition_slug = disposition_slug_for(
        status_slug: target_status_slug,
        intent: llm_result["intent"]
      )

      if status_changed?(target_status_slug, target_disposition_slug)
        Workflow::StatusTransitionService.new(
          record: conversation,
          target_status: target_status_slug,
          target_disposition: target_disposition_slug,
          notes: "llm_intent=#{llm_result['intent']}"
        ).call
      end

      conversation.update!(last_message_at: inbound_message.received_at || inbound_message.created_at)
    end

    def status_changed?(target_status_slug, target_disposition_slug)
      current_status_slug = conversation.status&.slug
      current_disposition_slug = conversation.disposition&.slug

      current_status_slug != target_status_slug || current_disposition_slug != target_disposition_slug
    end

    def disposition_slug_for(status_slug:, intent:)
      return "spam" if status_slug == "closed" && intent == "spam"
      return nil if status_slug != "active"

      ACTIVE_DISPOSITION_MAP.fetch(intent.to_s, "general")
    end

  end
end
