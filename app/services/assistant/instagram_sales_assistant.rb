module Assistant
  class InstagramSalesAssistant
    MAX_CONTEXT_MESSAGES = 10

    def initialize(conversation:, inbound_message:, account: InstagramAccount.singleton)
      @conversation = conversation
      @inbound_message = inbound_message
      @account = account

      provider_config = Assistant::LlmFactory.build
      @llm = provider_config.fetch(:llm)
      @provider_name = provider_config.fetch(:provider)
      @model_name = provider_config.fetch(:model)
      @business_content = account.business_content || InstagramAccountBusinessContent.new(instagram_account: account)
    end

    def call
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      validator = Assistant::OutputValidator.new(llm: llm)
      assistant = Langchain::Assistant.new(
        llm: llm,
        instructions: instructions(validator: validator),
        tools: tools,
        tool_choice: "auto"
      )

      assistant.add_messages(messages: conversation_history)
      assistant.add_message_and_run!(content: customer_message_prompt)

      raw_response = final_llm_message_from(assistant)&.content.to_s
      used_tools = tool_names_from(assistant)
      result = validator.call(raw_text: raw_response)
      result["used_tools"] = used_tools if used_tools.any?
      result["llm_metadata"] = {
        "provider" => provider_name,
        "model" => model_name,
        "latency_ms" => ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round,
        "raw_response" => raw_response.truncate(1000),
        "used_tools" => used_tools,
        "message_count" => assistant.messages.size
      }
      result
    rescue StandardError => e
      Rails.logger.error(
        "InstagramSalesAssistant failed conversation_id=#{conversation.id} provider=#{provider_name} model=#{model_name} error_class=#{e.class} error=#{e.message}"
      )
      fallback_result(e)
    end

    private

    attr_reader :conversation, :inbound_message, :account, :llm, :provider_name, :model_name, :business_content

    def instructions(validator:)
      <<~TEXT
        You are an Instagram sales assistant for the business below.

        #{business_content.summary}

        Rules:
        - Keep replies brief and natural.
        - Answer directly, then ask at most one useful follow-up question.
        - Use the FAQ, policy, and business context tools when the customer asks for factual business information.
        - Never invent pricing, stock, financing, availability, returns, refund, policy, or legal details.
        - If exact information is unavailable, say a team member can confirm it.

        #{validator.format_instructions}
      TEXT
    end

    def tools
      [
        Assistant::Tools::BusinessContextTool.new(business_content: business_content),
        Assistant::Tools::FaqLookupTool.new(business_content: business_content),
        Assistant::Tools::PolicyLookupTool.new(business_content: business_content)
      ]
    end

    def conversation_history
      conversation.instagram_messages
        .where.not(id: inbound_message.id)
        .recent_first
        .limit(MAX_CONTEXT_MESSAGES)
        .reverse
        .map do |message|
          {
            role: history_role_for(message),
            content: message.summary
          }
        end
    end

    def history_role_for(message)
      return "user" if message.customer?

      provider_name == "gemini" ? "model" : "assistant"
    end

    def customer_message_prompt
      <<~TEXT
        Customer message:
        #{inbound_message.content}

        Current conversation status: #{conversation.status&.slug || "active"}
        Current conversation disposition: #{conversation.disposition&.slug || "general"}
      TEXT
    end

    def final_llm_message_from(assistant)
      assistant.messages.reverse.find do |message|
        message.llm? && message.content.present?
      end
    end

    def tool_names_from(assistant)
      assistant.messages.flat_map do |message|
        Array(message.tool_calls).map do |tool_call|
          tool_call.dig("functionCall", "name") ||
            tool_call.dig(:functionCall, :name) ||
            tool_call.dig("function", "name") ||
            tool_call.dig(:function, :name)
        end
      end.compact.uniq
    end

    def fallback_result(error)
      {
        "reply_text" => "Thanks for your message. A team member can help with exact details.",
        "intent" => "faq",
        "status_slug" => "active",
        "disposition_slug" => "faq",
        "used_tools" => [],
        "notes" => "assistant_fallback",
        "llm_metadata" => {
          "provider" => provider_name,
          "model" => model_name,
          "error" => error.message
        }
      }
    end
  end
end
