module Crm
  class CreateOrUpdateLead
    def initialize(conversation:, memory:, llm_result:, escalation_result:)
      @conversation = conversation
      @memory = memory
      @llm_result = llm_result
      @escalation_result = escalation_result
    end

    def call
      lead = conversation.crm_lead || conversation.build_crm_lead
      lead.assign_attributes(
        lead_temperature: llm_result["lead_temperature"].presence || stage_to_temperature(conversation.lead_stage),
        intent_score: memory.intent_score,
        status: escalation_result["should_escalate"] ? "handoff_requested" : "open",
        requested_handoff: escalation_result["should_escalate"],
        summary: conversation.rolling_summary.to_s.truncate(500),
        contact_fields: contact_fields,
        unanswered_questions: Array(llm_result["unanswered_questions"]).first(10),
        payload: {
          escalation: escalation_result,
          llm_result: llm_result,
          memory: memory.extracted_facts
        }
      )
      lead.save!
      lead
    end

    private

    attr_reader :conversation, :memory, :llm_result, :escalation_result

    def contact_fields
      {
        customer_name: memory.customer_name,
        location: memory.location,
        budget: memory.budget,
        timeline_to_buy: memory.timeline_to_buy
      }.compact
    end

    def stage_to_temperature(stage)
      case stage
      when "qualified", "hot" then "hot"
      when "warm" then "warm"
      else "unknown"
      end
    end
  end
end
