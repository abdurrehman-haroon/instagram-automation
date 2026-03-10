module Llm
  class PromptBuilder
    MAX_CONTEXT_MESSAGES = 10

    def initialize(conversation:, inbound_message:)
      @conversation = conversation
      @inbound_message = inbound_message
    end

    def system_prompt
      <<~PROMPT
        You are an Instagram DM sales assistant.
        Rules:
        - Keep replies brief (1-3 short sentences).
        - Answer directly, then ask at most one useful follow-up question.
        - Never invent pricing, stock, financing, delivery, policy, or legal claims.
        - Use provided business profile as source of truth.
        - If information is unavailable, clearly say a human sales rep can help.
        - Return ONLY valid JSON using the requested schema.
      PROMPT
    end

    def user_prompt
      <<~PROMPT
        BUSINESS_PROFILE:
        #{business_profile_json}

        CONVERSATION_STATE:
        #{conversation_state_json}

        RECENT_MESSAGES:
        #{recent_messages_json}

        INCOMING_MESSAGE:
        #{incoming_message_json}

        Return JSON with keys:
        {
          "reply_text": "string",
          "intent": "string",
          "customer_signals": {
            "human_requested": true/false
          },
          "next_best_action": "string"
        }
      PROMPT
    end

    private

    attr_reader :conversation, :inbound_message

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
        current_status: conversation.status&.slug,
        current_disposition: conversation.disposition&.slug,
        message_count: conversation.instagram_messages.count,
        recent_window_size: MAX_CONTEXT_MESSAGES
      )
    end

    def business_profile_json
      JSON.pretty_generate(
        tone_of_voice: ENV.fetch("ASSISTANT_TONE", "concise,friendly,sales"),
        company_name: ENV["ASSISTANT_COMPANY_NAME"],
        company_description: ENV["ASSISTANT_COMPANY_DESCRIPTION"],
        faq: parsed_json_env("ASSISTANT_FAQ_JSON", {}),
        product_policy_context: ENV["ASSISTANT_POLICY_CONTEXT"],
        allowed_claims: ENV["ASSISTANT_ALLOWED_CLAIMS"],
        disallowed_claims: ENV["ASSISTANT_DISALLOWED_CLAIMS"]
      ).presence || "{}"
    end

    def incoming_message_json
      JSON.pretty_generate(
        role: inbound_message.role,
        content: inbound_message.content,
        platform_message_id: inbound_message.platform_message_id,
        timestamp: inbound_message.timestamp
      )
    end

    def parsed_json_env(key, fallback)
      raw = ENV[key]
      return fallback if raw.blank?

      JSON.parse(raw)
    rescue JSON::ParserError
      fallback
    end
  end
end
