module Llm
  class PromptBuilder
    MAX_CONTEXT_MESSAGES = 10

    def initialize(conversation:, memory:, business_context:, routing_result:, inbound_message:)
      @conversation = conversation
      @memory = memory
      @business_context = business_context
      @routing_result = routing_result
      @inbound_message = inbound_message
    end

    def system_prompt
      <<~PROMPT
        You are an Instagram DM sales assistant.
        Rules:
        - Keep replies brief (1-3 short sentences).
        - Answer directly, then ask at most one useful follow-up question.
        - Never invent pricing, stock, financing, delivery, policy, or legal claims.
        - Use business context as source of truth.
        - If information is missing, say a human sales rep can help.
        - Return ONLY valid JSON using the requested schema.
      PROMPT
    end

    def user_prompt
      <<~PROMPT
        BUSINESS_CONTEXT:
        #{business_context_json}

        CONVERSATION_STATE:
        #{conversation_state_json}

        RECENT_MESSAGES:
        #{recent_messages_json}

        INCOMING_MESSAGE:
        #{inbound_message_json}

        ROUTER_RESULT:
        #{routing_result_json}

        Return JSON with keys:
        {
          "reply_text": "string",
          "intent": "string",
          "lead_temperature": "unknown|warm|hot|qualified",
          "customer_signals": {
            "budget_mentioned": true/false,
            "timeline_mentioned": true/false,
            "human_requested": true/false
          },
          "should_escalate": true/false,
          "escalation_reason": "string or null",
          "next_best_action": "string",
          "unanswered_questions": ["string"],
          "state_updates": {
            "product_of_interest": "string or null",
            "budget": "string or null",
            "timeline_to_buy": "string or null",
            "location": "string or null",
            "financing_interest": true/false/null
          }
        }
      PROMPT
    end

    private

    attr_reader :conversation, :memory, :business_context, :routing_result, :inbound_message

    def recent_messages_json
      messages = conversation.instagram_messages.recent_first.limit(MAX_CONTEXT_MESSAGES).map do |message|
        {
          role: message.role,
          content: message.summary,
          timestamp: message.timestamp
        }
      end.reverse
      JSON.pretty_generate(messages)
    end

    def conversation_state_json
      JSON.pretty_generate(
        conversation_id: conversation.id,
        status: conversation.status,
        lead_stage: conversation.lead_stage,
        rolling_summary: conversation.rolling_summary,
        memory: {
          product_of_interest: memory.product_of_interest,
          budget: memory.budget,
          location: memory.location,
          timeline_to_buy: memory.timeline_to_buy,
          financing_interest: memory.financing_interest,
          wants_human: memory.wants_human,
          intent_score: memory.intent_score,
          extracted_facts: memory.extracted_facts
        }
      )
    end

    def business_context_json
      JSON.pretty_generate(
        page_account_id: business_context.page_account_id,
        tone_of_voice: business_context.tone_of_voice,
        company_description: business_context.company_description,
        faq: business_context.faq,
        product_policy_context: business_context.product_policy_context,
        allowed_claims: business_context.allowed_claims,
        disallowed_claims: business_context.disallowed_claims,
        escalation_rules: business_context.escalation_rules
      )
    end

    def inbound_message_json
      JSON.pretty_generate(
        role: inbound_message.role,
        content: inbound_message.content,
        external_message_id: inbound_message.external_message_id,
        timestamp: inbound_message.timestamp
      )
    end

    def routing_result_json
      JSON.pretty_generate(routing_result)
    end
  end
end
