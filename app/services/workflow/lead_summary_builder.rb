module Workflow
  class LeadSummaryBuilder
    RECENT_MESSAGES_LIMIT = 5

    def initialize(conversation:, batch:, conversation_state:)
      @conversation = conversation
      @batch = batch
      @conversation_state = conversation_state
    end

    def call
      {
        "customer" => customer_payload,
        "conversation" => { "id" => conversation.id },
        "product" => product_of_interest,
        "handoff_reason" => handoff_reason,
        "latest_customer_message" => latest_customer_message,
        "collected_info" => collected_info,
        "missing_info" => missing_info,
        "recent_messages" => recent_messages
      }
    end

    private

    attr_reader :batch, :conversation, :conversation_state

    def recent_messages
      conversation.instagram_messages.recent_first.limit(RECENT_MESSAGES_LIMIT).map do |message|
        {
          "role" => message.role,
          "direction" => message.direction,
          "summary" => message.summary,
          "timestamp" => message.timestamp
        }.compact
      end.reverse
    end

    def customer_payload
      {
        "display_name" => conversation.instagram_contact&.display_name,
        "username" => conversation.instagram_contact&.username,
        "ig_scoped_user_id" => conversation.instagram_contact&.ig_scoped_user_id
      }.compact
    end

    def product_of_interest
      value = conversation_state["product_reference_value"].to_s.strip
      value.presence || "Not identified"
    end

    def handoff_reason
      return "Interested buyer with required contact details collected for human follow-up." if ready_for_followup?

      "Customer inquiry needs human follow-up."
    end

    def latest_customer_message
      text = batch.latest_message&.content.to_s.strip
      return text if text.present?

      batch.latest_message&.summary.to_s.strip.presence || "No text provided"
    end

    def collected_info
      details = conversation_state.fetch("customer_details", {})
      {
        "phone" => details["phone"].to_s.strip.presence,
        "city" => details["city"].to_s.strip.presence
      }.compact
    end

    def missing_info
      details = conversation_state.fetch("customer_details", {})
      %w[phone city].select { |field| details[field].to_s.strip.blank? }
    end

    def ready_for_followup?
      conversation_state["ready_for_human_followup"] == true
    end
  end
end
