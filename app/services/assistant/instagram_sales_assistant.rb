require "json"

module Assistant
  class InstagramSalesAssistant
    def initialize(conversation:, inbound_message:, inbound_batch: nil, account: InstagramAccount.singleton, flow_definition: nil)
      @conversation = conversation
      @inbound_message = inbound_message
      @inbound_batch = inbound_batch
      @account = account
      @policy_resolver = Instagram::Policies::PolicyResolver.new
      @prompt_profile = policy_resolver.prompt_profile

      provider_config = Assistant::LlmFactory.build
      @llm = provider_config.fetch(:llm)
      @provider_name = provider_config.fetch(:provider)
      @model_name = provider_config.fetch(:model)
      @chat_options = provider_config.fetch(:chat_options, {})
      @business_content = account.business_content || InstagramAccountBusinessContent.new(instagram_account: account)
      @flow_definition = (flow_definition || Conversations::CheckpointFlowResolver.new(account: account).call).deep_stringify_keys
      @retrieved_chunks = Assistant::KnowledgeRetriever.new(account: account).call(query: retrieval_query)
    end

    def call
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      validator = Assistant::OutputValidator.new(llm: llm)
      raw_response, message_count = generate_response(validator: validator)
      result = validator.call(raw_text: raw_response)
      result["used_tools"] = []
      result["llm_metadata"] = {
        "provider" => provider_name,
        "model" => model_name,
        "latency_ms" => ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round,
        "raw_response" => raw_response.truncate(1000),
        "used_tools" => [],
        "message_count" => message_count,
        "batch_message_ids" => inbound_batch.message_ids,
        "batch_shared_content_count" => inbound_batch.shared_content.size,
        "batch_external_product_link_count" => inbound_batch.external_product_links.size,
        "retrieval_strategy" => "pre_retrieved_pgvector",
        "retrieved_chunks" => retrieved_chunks.map do |chunk|
          {
            "id" => chunk.id,
            "source_kind" => chunk.source_kind,
            "source_key" => chunk.source_key,
            "title" => chunk.title,
            "score" => chunk.score
          }.compact
        end,
        "checkpoint_flow_slug" => flow_definition["slug"],
        "prompt_profile_key" => prompt_profile.key,
        "prompt_profile_version" => prompt_profile.version
      }
      result
    rescue StandardError => e
      Rails.logger.error(
        "InstagramSalesAssistant failed conversation_id=#{conversation.id} provider=#{provider_name} model=#{model_name} error_class=#{e.class} error=#{e.message}"
      )
      fallback_result(e)
    end

    private

    attr_reader :conversation, :inbound_message, :inbound_batch, :account, :llm, :provider_name, :model_name, :chat_options, :business_content, :flow_definition, :retrieved_chunks, :policy_resolver, :prompt_profile

    def instructions(validator:)
      <<~TEXT
        RESPONSE FORMAT RULES:
        #{bullet_lines(prompt_profile.data.fetch("response_format_rules", []))}

        Valid example:
        #{JSON.pretty_generate(prompt_profile.data.fetch("output_example", {}))}

        You are an Instagram sales assistant for the business below.

        Authoritative business context for this turn:
        #{retrieved_knowledge_text}

        Active buyer checkpoint flow for this account:
        #{JSON.pretty_generate(flow_definition)}

        Current Rails-planned next goal:
        #{current_target_goal}

        Rules:
        #{bullet_lines(prompt_profile.data.fetch("assistant_rules", []))}

        #{validator.format_instructions}
      TEXT
    end

    def conversation_history
      conversation.instagram_messages
        .where.not(id: inbound_batch.message_ids)
        .recent_first
        .limit(prompt_profile.data.fetch("max_context_messages", 10))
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
      shared_content_lines = Array(inbound_batch.shared_content).map do |item|
        [
          "- type: #{item['content_type'] || 'post'}",
          ("  title: #{item['title']}" if item["title"].present?),
          ("  media_id: #{item['media_id']}" if item["media_id"].present?)
        ].compact.join("\n")
      end.join("\n")

      external_link_lines = Array(inbound_batch.external_product_links).map { |url| "- #{url}" }.join("\n")

      <<~TEXT
        Customer turn input:
        #{inbound_batch.assistant_input.presence || inbound_message.content}

        Shared content in this turn:
        #{shared_content_lines.presence || "- none"}

        External product links in this turn:
        #{external_link_lines.presence || "- none"}

        Current checkpoint state:
        #{JSON.pretty_generate(conversation.sales_checkpoint_state)}

        Current conversation status: #{conversation.status&.slug || "active"}
        Current conversation disposition: #{conversation.disposition&.slug || "general"}
      TEXT
    end

    def generate_response(validator:)
      provider_name == "gemini" ? generate_gemini_response(validator: validator) : generate_assistant_response(validator: validator)
    end

    def generate_gemini_response(validator:)
      messages = gemini_messages
      response = llm.chat(
        messages: messages,
        system: instructions(validator: validator),
        model: model_name,
        **chat_options
      )

      [response.chat_completion.to_s, messages.size + 1]
    end

    def generate_assistant_response(validator:)
      assistant = Langchain::Assistant.new(
        llm: llm,
        instructions: instructions(validator: validator)
      )

      assistant.add_messages(messages: conversation_history)
      assistant.add_message_and_run!(content: customer_message_prompt)

      [final_llm_message_from(assistant)&.content.to_s, assistant.messages.size]
    end

    def gemini_messages
      conversation_history.map do |message|
        {
          role: message.fetch(:role),
          parts: [{ text: message.fetch(:content) }]
        }
      end + [
        {
          role: "user",
          parts: [{ text: customer_message_prompt }]
        }
      ]
    end

    def retrieved_knowledge_text
      if retrieved_chunks.any?
        retrieved_chunks.map do |chunk|
          [
            "[#{chunk.source_kind}] #{chunk.title}",
            chunk.content
          ].join("\n")
        end.join("\n\n")
      else
        business_content.summary.presence || "No stored business knowledge was retrieved for this turn."
      end
    end

    def retrieval_query
      inbound_batch.assistant_input.presence || inbound_message.content.to_s
    end

    def current_target_goal
      Conversations::CheckpointPlanner.new(
        checkpoint_state: conversation.sales_checkpoint_state,
        flow_definition: flow_definition
      ).call
    end

    def final_llm_message_from(assistant)
      assistant.messages.reverse.find do |message|
        message.llm? && message.content.present?
      end
    end

    def fallback_result(error)
      {
        "reply_text" => prompt_profile.data.fetch("fallback_reply_text", PromptProfile::DEFAULT_PROFILE.fetch("fallback_reply_text")),
        "intent" => "unknown",
        "status_slug" => "active",
        "disposition_slug" => "general",
        "checkpoint_updates" => {
          "pricing_discussed" => false,
          "delivery_discussed" => false,
          "charges_discussed" => false,
          "purchase_intent_confirmed" => false
        },
        "next_goal" => "capture_product_context",
        "contact_request" => {
          "request_phone" => false,
          "request_city" => false,
          "city_quick_replies" => false
        },
        "used_tools" => [],
        "handoff_ready" => false,
        "llm_metadata" => {
          "provider" => provider_name,
          "model" => model_name,
          "error" => error.message,
          "retrieval_strategy" => "pre_retrieved_pgvector",
          "checkpoint_flow_slug" => flow_definition["slug"],
          "prompt_profile_key" => prompt_profile.key,
          "prompt_profile_version" => prompt_profile.version
        }
      }
    end

    def bullet_lines(items)
      Array(items).filter_map { |item| item.to_s.strip.presence }.map { |line| "- #{line}" }.join("\n")
    end
  end
end
