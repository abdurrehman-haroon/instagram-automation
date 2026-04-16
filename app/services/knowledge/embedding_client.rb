require "digest"
require "httparty"
require "pgvector"

module Knowledge
  class EmbeddingClient
    DEFAULT_MODEL = "gemini-embedding-001".freeze
    DEFAULT_DIMENSIONS = 768
    EMBED_CONTENT_URL = "https://generativelanguage.googleapis.com/v1beta/models/%{model}:embedContent".freeze

    def initialize(api_key: nil, model: nil, output_dimensionality: nil)
      @api_key = api_key.presence || ENV["GEMINI_API_KEY"].presence || ENV["GOOGLE_GEMINI_API_KEY"].presence
      @model = model.presence || ENV.fetch("GEMINI_EMBEDDING_MODEL", DEFAULT_MODEL)
      @output_dimensionality = normalized_dimension(output_dimensionality || ENV.fetch("AI_EMBEDDING_DIMENSIONS", DEFAULT_DIMENSIONS.to_s))
    end

    def embed(texts:)
      normalized_texts = Array(texts).map { |text| text.to_s.squish }.reject(&:blank?)
      return [] if normalized_texts.empty?

      return fallback_embeddings(normalized_texts) if use_fallback_embeddings?

      normalized_texts.map { |text| remote_embedding_for(text) }
    rescue StandardError => e
      Rails.logger.warn("EmbeddingClient remote embedding failed, falling back locally: #{e.class}: #{e.message}")
      fallback_embeddings(normalized_texts)
    end

    def embed_one(text:)
      embed(texts: [text]).first || fallback_embedding_for(text.to_s)
    end

    private

    attr_reader :api_key, :model, :output_dimensionality

    def use_fallback_embeddings?
      ActiveModel::Type::Boolean.new.cast(ENV.fetch("ASSISTANT_LOCAL_EMBEDDINGS_ONLY", "false")) || api_key.blank?
    end

    def remote_embedding_for(text)
      response = HTTParty.post(
        format(EMBED_CONTENT_URL, model: model),
        headers: {
          "x-goog-api-key" => api_key,
          "Content-Type" => "application/json"
        },
        body: {
          model: "models/#{model}",
          content: {
            parts: [
              { text: text }
            ]
          },
          outputDimensionality: output_dimensionality
        }.to_json,
        timeout: 10
      )

      parsed = response.parsed_response
      unless response.success?
        raise StandardError, parsed.inspect.presence || "Embedding request failed with status #{response.code}"
      end

      values = Array(parsed.dig("embedding", "values"))
      raise StandardError, "Embedding response did not contain values" if values.empty?

      normalize_vector(values)
    end

    def fallback_embeddings(texts)
      Array(texts).map { |text| fallback_embedding_for(text) }
    end

    def fallback_embedding_for(text)
      vector = Array.new(output_dimensionality, 0.0)
      tokens = text.to_s.downcase.scan(/[a-z0-9]+/)
      tokens = [text.to_s.downcase] if tokens.empty?

      tokens.each do |token|
        digest = Digest::SHA256.digest(token)
        output_dimensionality.times do |index|
          byte = digest.getbyte(index % digest.bytesize)
          vector[index] += ((byte / 255.0) * 2.0) - 1.0
        end
      end

      normalize_vector(vector)
    end

    def normalize_vector(values)
      vector = values.map(&:to_f)
      magnitude = Math.sqrt(vector.sum { |value| value * value })
      return vector if magnitude.zero?

      vector.map { |value| (value / magnitude).round(8) }
    end

    def normalized_dimension(value)
      parsed = value.to_i
      parsed.positive? ? parsed : DEFAULT_DIMENSIONS
    end
  end
end
