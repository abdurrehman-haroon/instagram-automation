module Ai
  class LlmFactory
    SUPPORTED_PROVIDERS = %w[gemini groq ollama].freeze
    DEFAULT_MODELS = {
      "gemini" => "gemini-2.5-flash",
      "groq" => "meta-llama/llama-4-scout-17b-16e-instruct",
      "ollama" => "qwen2.5:0.5b"
    }.freeze
    DEFAULT_CHAT_OPTIONS = {
      "gemini" => {
        response_format: "application/json"
      }.freeze,
      "groq" => {
        response_format: { type: "json_object" }
      }.freeze,
      "ollama" => {}.freeze
    }.freeze
    MODEL_ENV_KEYS = {
      "gemini" => "GEMINI_MODEL",
      "groq" => "GROQ_MODEL",
      "ollama" => "OLLAMA_MODEL"
    }.freeze
    PROVIDER_FLAG_ENV_KEYS = {
      "groq" => "AI_USE_GROQ",
      "gemini" => "AI_USE_GEMINI",
      "ollama" => "AI_USE_OLLAMA"
    }.freeze

    def self.build
      provider = active_provider
      raise ArgumentError, unsupported_provider_message(provider) unless SUPPORTED_PROVIDERS.include?(provider)

      case provider
      when "gemini"
        build_gemini(model: model_for(provider))
      when "groq"
        build_groq(model: model_for(provider))
      when "ollama"
        build_ollama(model: model_for(provider))
      end
    end

    def self.build_gemini(model:)
      api_key = ENV["GEMINI_API_KEY"].presence || ENV["GOOGLE_GEMINI_API_KEY"].presence
      raise ArgumentError, "Missing GEMINI_API_KEY" if api_key.blank?

      {
        llm: Langchain::LLM::GoogleGemini.new(
          api_key: api_key,
          default_options: {
            chat_model: model,
            temperature: temperature
          }
        ),
        provider: "gemini",
        model: model,
        chat_options: DEFAULT_CHAT_OPTIONS.fetch("gemini")
      }
    end

    def self.build_groq(model:)
      api_key = ENV["GROQ_API_KEY"].presence
      raise ArgumentError, "Missing GROQ_API_KEY" if api_key.blank?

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
        chat_options: DEFAULT_CHAT_OPTIONS.fetch("groq")
      }
    end

    def self.build_ollama(model:)
      {
        llm: Langchain::LLM::Ollama.new(
          url: ENV.fetch("OLLAMA_BASE_URL", "http://192.168.56.1:11434"),
          default_options: {
            chat_model: model,
            temperature: temperature,
            options: {
              num_predict: ENV.fetch("OLLAMA_NUM_PREDICT", "120").to_i
            }
          }
        ),
        provider: "ollama",
        model: model,
        chat_options: DEFAULT_CHAT_OPTIONS.fetch("ollama")
      }
    end

    def self.active_provider
      enabled_provider = PROVIDER_FLAG_ENV_KEYS.find do |_provider, env_key|
        ActiveModel::Type::Boolean.new.cast(ENV[env_key])
      end&.first

      enabled_provider.presence || ENV.fetch("AI_PROVIDER", "groq").to_s
    end

    def self.model_for(provider)
      ENV[MODEL_ENV_KEYS.fetch(provider)].presence || DEFAULT_MODELS.fetch(provider)
    end

    def self.temperature
      ENV.fetch("AI_TEMPERATURE", "0.2").to_f
    end

    def self.unsupported_provider_message(provider)
      "Unsupported AI provider: #{provider}. Supported providers: #{SUPPORTED_PROVIDERS.join(', ')}"
    end
  end
end
