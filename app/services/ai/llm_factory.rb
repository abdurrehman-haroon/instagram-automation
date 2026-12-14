module Ai
  class LlmFactory
    DEFAULT_VISION_MODEL = "qwen/qwen3.8-27b".freeze

    def self.build
      api_key = ENV["GROQ_API_KEY"].presence
      raise ArgumentError, "Missing GROQ_API_KEY" if api_key.blank?
      models = DmSetting.current.ai_models
      vision_model = ENV["GROQ_VISION_MODEL"].presence || DEFAULT_VISION_MODEL

      llm = Langchain::LLM::OpenAI.new(
        api_key: api_key,
        llm_options: {
          uri_base: ENV.fetch("GROQ_BASE_URL", "https://api.groq.com/openai")
        },
        default_options: {
          chat_model: models.first,
          temperature: temperature
        }
      )
      # langchainrb drops parameters it does not know about.
      llm.chat_parameters.update(reasoning_effort: {})

      {
        llm: llm,
        provider: "groq",
        text_models: models.map { |model| [ model, chat_options(model) ] },
        vision: { model: vision_model, chat_options: chat_options(vision_model) }
      }
    end

    def self.chat_options(model)
      {
        max_tokens: ENV.fetch("GROQ_MAX_TOKENS", "800").to_i,
        reasoning_effort: reasoning_effort(model)
      }.compact
    end

    # Replies are short, so keep reasoning to a minimum.
    def self.reasoning_effort(model)
      return "low" if model.start_with?("openai/gpt-oss")

      "none" if model.start_with?("qwen/qwen3.8")
    end

    def self.temperature
      ENV.fetch("AI_TEMPERATURE", "0.2").to_f
    end
  end
end
