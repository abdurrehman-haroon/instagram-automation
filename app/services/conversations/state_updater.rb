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
      "complaint" => "complaint",
      "support" => "general",
      "unknown" => "general"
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
      target_status_slug = llm_result["status_slug"].presence || (llm_result["intent"] == "spam" ? "closed" : "active")
      target_status = InstagramConversation.status_by_slug!(target_status_slug)
      target_disposition = disposition_for(status: target_status)

      attributes = {
        last_message_at: inbound_message.received_at || inbound_message.created_at
      }
      attributes[:status] = target_status if target_status.present?
      attributes[:disposition] = target_disposition if target_disposition.present? || target_status&.requires_disposition? == false

      conversation.update!(attributes)
    end

    def disposition_for(status:)
      return nil unless status
      slug = llm_result["disposition_slug"].to_s
      return status.dispositions.active.find_by(slug: slug) if slug.present?
      return status.dispositions.active.find_by(slug: "spam") if status.slug == "closed" && llm_result["intent"] == "spam"
      return nil unless status.slug == "active"

      fallback_slug = ACTIVE_DISPOSITION_MAP.fetch(llm_result["intent"].to_s, "general")
      status.dispositions.active.find_by(slug: fallback_slug) || status.dispositions.active.find_by(slug: "general")
    end
  end
end
