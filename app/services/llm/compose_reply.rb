module Llm
  class ComposeReply
    def initialize(conversation:, inbound_message:, client: Llm::OllamaClient.new)
      @conversation = conversation
      @inbound_message = inbound_message
      @client = client
    end

    def call
      prompt_builder = Llm::PromptBuilder.new(
        conversation: conversation,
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
      fallback
    end

    private

    attr_reader :conversation, :inbound_message, :client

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

    def fallback
      {
        "reply_text" => "Thanks for your message. A sales rep will assist you shortly.",
        "intent" => "faq",
        "customer_signals" => {
          "human_requested" => false
        },
        "next_best_action" => "fallback_reply",
        "llm_metadata" => {}
      }
    end
  end
end
