module Llm
  class OllamaClient
    class Error < StandardError; end

    DEFAULT_TIMEOUT = 25
    DEFAULT_NUM_PREDICT = 60

    def initialize(base_url: ENV.fetch("OLLAMA_BASE_URL", "http://192.168.56.1:11434"))
      @base_url = base_url.delete_suffix("/")
    end

    def generate(prompt:, system:, keep_alive: ENV.fetch("OLLAMA_KEEP_ALIVE", "30m"), num_predict: ENV.fetch("OLLAMA_NUM_PREDICT", DEFAULT_NUM_PREDICT))
      response = HTTParty.post(
        "#{base_url}/api/generate",
        headers: { "Content-Type" => "application/json" },
        body: JSON.generate(
          model: model,
          prompt: prompt,
          system: system,
          format: "json",
          stream: false,
          keep_alive: keep_alive,
          options: { num_predict: num_predict.to_i }
        ),
        timeout: timeout_seconds
      )

      raise Error, response_message(response) unless response.success?

      parsed = response.parsed_response
      raise Error, "Invalid Ollama response format" unless parsed.is_a?(Hash)

      parsed
    rescue Net::OpenTimeout, Net::ReadTimeout => e
      raise Error, "Ollama timeout: #{e.message}"
    rescue HTTParty::Error => e
      raise Error, "Ollama request failed: #{e.message}"
    end

    private

    attr_reader :base_url

    def model
      ENV.fetch("OLLAMA_MODEL", "qwen2.5:0.5b")
    end

    def timeout_seconds
      ENV.fetch("OLLAMA_TIMEOUT_SECONDS", DEFAULT_TIMEOUT).to_i
    end

    def response_message(response)
      body = response.parsed_response
      return response.body.to_s if body.blank?

      body["error"] || body.to_s
    end
  end
end
