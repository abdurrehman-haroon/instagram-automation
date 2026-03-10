module Conversations
  class StateUpdater
    LEAD_STAGE_ORDER = %w[unknown browsing warm hot qualified].freeze

    def initialize(conversation:, memory:, inbound_message:, routing_result:, llm_result:, escalation_result:)
      @conversation = conversation
      @memory = memory
      @inbound_message = inbound_message
      @routing_result = routing_result
      @llm_result = llm_result
      @escalation_result = escalation_result
    end

    def call
      ActiveRecord::Base.transaction do
        update_memory!
        update_conversation!
      end
    end

    def self.build_rolling_summary(conversation:, max_messages: 12)
      recent = conversation.instagram_messages.recent_first.limit(max_messages).to_a.reverse
      lines = recent.map do |msg|
        role = msg.role.to_s.capitalize
        body = msg.summary.to_s.strip.gsub(/\s+/, " ")
        "#{role}: #{body}".truncate(180)
      end
      lines.join("\n").truncate(1500)
    end

    private

    attr_reader :conversation, :memory, :inbound_message, :routing_result, :llm_result, :escalation_result

    def update_memory!
      state_updates = llm_result.fetch("state_updates", {})
      extracted = memory.extracted_facts || {}
      extracted.merge!(sanitize_updates(state_updates))
      extracted["last_intent"] = routing_result["intent"]
      extracted["last_customer_message"] = inbound_message.content.to_s.truncate(240)

      memory.assign_attributes(
        product_of_interest: state_updates["product_of_interest"].presence || memory.product_of_interest,
        budget: state_updates["budget"].presence || memory.budget,
        location: state_updates["location"].presence || memory.location,
        timeline_to_buy: state_updates["timeline_to_buy"].presence || memory.timeline_to_buy,
        financing_interest: state_updates.key?("financing_interest") ? state_updates["financing_interest"] : memory.financing_interest,
        wants_human: escalation_result["should_escalate"] || truthy?(llm_result.dig("customer_signals", "human_requested")) || memory.wants_human,
        intent_score: [memory.intent_score.to_i + routing_result["intent_score_delta"].to_i, 100].min,
        last_classification: routing_result["intent"],
        objections: llm_result["objection"].presence || memory.objections,
        extracted_facts: extracted
      )
      memory.save!
    end

    def update_conversation!
      stage = determine_stage
      conversation.assign_attributes(
        status: escalation_result["should_escalate"] ? "escalated" : "active",
        lead_stage: stage,
        escalation_requested_at: escalation_result["should_escalate"] ? Time.current : conversation.escalation_requested_at,
        last_message_at: inbound_message.received_at || inbound_message.created_at,
        rolling_summary: self.class.build_rolling_summary(conversation: conversation),
        last_classification: routing_result["intent"],
        handoff_payload: escalation_result["handoff_payload"].presence || conversation.handoff_payload
      )
      conversation.save!
    end

    def determine_stage
      mapped = case memory.intent_score.to_i
      when 0..2 then "browsing"
      when 3..5 then "warm"
      when 6..8 then "hot"
      else "qualified"
      end

      escalation_result["should_escalate"] ? "qualified" : highest_stage(conversation.lead_stage, mapped)
    end

    def highest_stage(current, candidate)
      current_idx = LEAD_STAGE_ORDER.index(current) || 0
      candidate_idx = LEAD_STAGE_ORDER.index(candidate) || 0
      LEAD_STAGE_ORDER[[current_idx, candidate_idx].max]
    end

    def truthy?(value)
      ActiveModel::Type::Boolean.new.cast(value)
    end

    def sanitize_updates(state_updates)
      state_updates.each_with_object({}) do |(key, value), out|
        next if value.nil?
        next if value.is_a?(String) && value.strip.empty?

        out[key] = value
      end
    end
  end
end
