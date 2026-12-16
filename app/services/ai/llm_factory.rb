module Ai
  # Connects to every AI model in the DM settings. Models are named "provider:model", so one list can mix providers:
  # the bot tries them in order and uses the next one while a model is limited, out of credit or down.
  class LlmFactory
    PROVIDERS = {
      "deepinfra" => { api_key: "DEEPINFRA_API_KEY", uri_base: "https://api.deepinfra.com", api_version: "v1/openai" },
      "groq" => { api_key: "GROQ_API_KEY", uri_base: ENV.fetch("GROQ_BASE_URL", "https://api.groq.com/openai") }
    }.freeze
    MODEL_NAME = %r{\A(?:#{PROVIDERS.keys.join("|")}):\S+\z}

    # name is "provider:model", as saved in the settings; id is the model's name at its provider.
    Model = Data.define(:name, :provider, :id, :llm, :chat_options)

    def self.build
      settings = DmSetting.current
      llms = {}
      text_models = settings.ai_models.filter_map { |name| model(name, llms) }
      raise ArgumentError, "No AI model has an API key: set DEEPINFRA_API_KEY or GROQ_API_KEY" if text_models.empty?

      {
        text_models: text_models,
        vision_models: settings.vision_models.filter_map { |name| model(name, llms) },
        voice_models: settings.voice_models.filter_map { |name| model(name, llms) }
      }
    end

    # A model whose provider has no API key in this environment is left out, so the others are used.
    def self.model(name, llms)
      provider, id = name.split(":", 2)
      settings = PROVIDERS[provider]
      api_key = settings && ENV[settings[:api_key]].presence
      return if api_key.nil? || id.blank?

      llms[provider] ||= llm(settings, api_key)
      Model.new(name: name, provider: provider, id: id, llm: llms[provider], chat_options: chat_options(id))
    end

    def self.llm(settings, api_key)
      llm = Langchain::LLM::OpenAI.new(
        api_key: api_key,
        llm_options: settings.slice(:uri_base, :api_version),
        default_options: { temperature: temperature }
      )
      # langchainrb drops parameters it does not know about.
      llm.chat_parameters.update(reasoning_effort: {})
      llm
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
