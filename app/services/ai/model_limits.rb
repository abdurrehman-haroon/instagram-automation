module Ai
  # Remembers which AI models Groq has rate-limited, and until when, so the next one is used meanwhile.
  # Kept in Redis because every Sidekiq process must see the same limits.
  module ModelLimits
    KEY_PREFIX = "ai_model_limited:".freeze
    DEFAULT_WAIT = 60

    def self.available?(model)
      Sidekiq.redis { |redis| redis.call("EXISTS", KEY_PREFIX + model) }.zero?
    end

    def self.limited!(model, error)
      seconds = error.response&.dig(:headers, "retry-after").to_i
      seconds = DEFAULT_WAIT unless seconds.positive?
      Rails.logger.warn("ai_model.rate_limited model=#{model} seconds=#{seconds}")
      Sidekiq.redis { |redis| redis.call("SET", KEY_PREFIX + model, "1", "EX", seconds) }
    end
  end
end
