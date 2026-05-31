module Ai
  class LlmFactory
    DEFAULT_MODEL = "meta-llama/llama-4-scout-17b-16e-instruct".freeze
    CHAT_OPTIONS = {
      response_format: { type: "json_object" }
    }.freeze

    def self.build
      api_key = ENV["GROQ_API_KEY"].presence
      raise ArgumentError, "Missing GROQ_API_KEY" if api_key.blank?
      model = ENV["GROQ_MODEL"].presence || DEFAULT_MODEL

      {
        llm: Langchain::LLM::OpenAI.new(
          api_key: api_key,
          llm_options: {
            uri_base: ENV.fetch("GROQ_BASE_URL", "https://api.groq.com/openai")
          },
          default_options: {
            chat_model: model,
            temperature: temperature,
            max_tokens: ENV.fetch("GROQ_MAX_TOKENS", "700").to_i
          }
        ),
        provider: "groq",
        model: model,
        chat_options: CHAT_OPTIONS
      }
    end

    def self.temperature
      ENV.fetch("AI_TEMPERATURE", "0.2").to_f
    end
  end
end
