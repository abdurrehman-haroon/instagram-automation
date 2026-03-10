module Conversations
  class EscalationDecider
    DEFAULT_THRESHOLD = 7

    def initialize(conversation:, memory:, routing_result:, llm_result:, business_context:)
      @conversation = conversation
      @memory = memory
      @routing_result = routing_result
      @llm_result = llm_result
      @business_context = business_context
    end

    def call
      should_escalate, reason = determine
      {
        "should_escalate" => should_escalate,
        "reason" => reason,
        "handoff_payload" => should_escalate ? build_handoff_payload(reason) : nil
      }
    end

    private

    attr_reader :conversation, :memory, :routing_result, :llm_result, :business_context

    def determine
      return [true, "conversation_already_escalated"] if conversation.escalated?
      return [true, "explicit_human_request"] if explicit_human_request?
      return [true, "complaint_or_risk"] if complaint_or_risk?
      return [true, "unsupported_or_low_confidence"] if llm_low_confidence?
      return [true, "high_intent_score"] if cumulative_intent_score >= threshold
      return [true, llm_result["escalation_reason"].presence || "model_recommended"] if truthy?(llm_result["should_escalate"])

      [false, nil]
    end

    def explicit_human_request?
      routing_result.dig("signals", :asks_human) ||
        truthy?(llm_result.dig("customer_signals", "human_requested")) ||
        truthy?(memory.wants_human)
    end

    def complaint_or_risk?
      routing_result.dig("signals", :complaint) || routing_result["intent"] == "complaint"
    end

    def llm_low_confidence?
      llm_result["next_best_action"] == "fallback_handoff"
    end

    def cumulative_intent_score
      memory.intent_score.to_i + routing_result["intent_score_delta"].to_i
    end

    def threshold
      (business_context.escalation_rules || {}).fetch("intent_score_threshold", DEFAULT_THRESHOLD).to_i
    end

    def build_handoff_payload(reason)
      {
        conversation_id: conversation.id,
        customer_handle: conversation.instagram_contact&.username || conversation.instagram_user_id,
        lead_temperature: llm_result["lead_temperature"] || "hot",
        summary: conversation.rolling_summary.to_s.truncate(400),
        requested_handoff: true,
        reason: reason,
        contact_fields: {
          phone: memory.extracted_facts["phone"],
          preferred_time: memory.extracted_facts["preferred_time"]
        }.compact,
        unanswered_questions: Array(llm_result["unanswered_questions"]).presence || []
      }
    end

    def truthy?(value)
      ActiveModel::Type::Boolean.new.cast(value)
    end
  end
end
