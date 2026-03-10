module Llm
  class ComposeReply
    def initialize(conversation:, memory:, business_context:, routing_result:, inbound_message:, client: Llm::OllamaClient.new)
      @conversation = conversation
      @memory = memory
      @business_context = business_context
      @routing_result = routing_result
      @inbound_message = inbound_message
      @client = client
    end

    def call
      prompt_builder = Llm::PromptBuilder.new(
        conversation: conversation,
        memory: memory,
        business_context: business_context,
        routing_result: routing_result,
        inbound_message: inbound_message
      )

      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = with_retries do
        client.generate(
          prompt: prompt_builder.user_prompt,
          system: prompt_builder.system_prompt
        )
      end
      latency_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round

      parsed = Llm::ParseStructuredResponse.new(raw_text: response["response"]).call
      parsed["llm_metadata"] = {
        model: response["model"],
        latency_ms: latency_ms,
        eval_count: response["eval_count"],
        prompt_eval_count: response["prompt_eval_count"],
        done_reason: response["done_reason"],
        raw_response: response["response"].to_s.truncate(1000)
      }.compact
      parsed
    rescue Llm::OllamaClient::Error => e
      Rails.logger.error("LLM compose failed: #{e.message}")
      fallback(e.message)
    end

    private

    attr_reader :conversation, :memory, :business_context, :routing_result, :inbound_message, :client

    def with_retries(max_attempts: 2)
      attempts = 0
      begin
        attempts += 1
        yield
      rescue Llm::OllamaClient::Error
        raise if attempts >= max_attempts

        sleep(0.4 * attempts)
        retry
      end
    end

    def fallback(reason)
      {
        "reply_text" => "Thanks for your message. A sales rep will assist you shortly.",
        "intent" => routing_result["intent"] || "faq",
        "lead_temperature" => "unknown",
        "customer_signals" => {
          "budget_mentioned" => routing_result.dig("signals", :budget_mentioned) || false,
          "timeline_mentioned" => false,
          "human_requested" => routing_result.dig("signals", :asks_human) || false
        },
        "should_escalate" => true,
        "escalation_reason" => "llm_error:#{reason}",
        "next_best_action" => "fallback_handoff",
        "unanswered_questions" => [],
        "state_updates" => {
          "product_of_interest" => nil,
          "budget" => nil,
          "timeline_to_buy" => nil,
          "location" => nil,
          "financing_interest" => nil
        },
        "llm_metadata" => {}
      }
    end
  end
end
