module Ai
  # Remembers which AI models can't be used for now, and until when, so the next one is used meanwhile.
  # Kept in Redis because every Sidekiq process must see the same limits.
  module ModelLimits
    KEY_PREFIX = "ai_model_limited:".freeze
    DEFAULT_WAIT = 60
    # A rate limit, a bad key or no credit left (401, 402, 403), or the provider being down.
    UNAVAILABLE_STATUSES = [ 401, 402, 403, 429 ].freeze

    def self.available?(model)
      Sidekiq.redis { |redis| redis.call("EXISTS", KEY_PREFIX + model) }.zero?
    end

    # Whether an error means the next model should be tried. Other errors are about the request itself.
    def self.unavailable?(error)
      return true if error.is_a?(Faraday::ConnectionFailed) || error.is_a?(Faraday::TimeoutError)

      status = error.response_status
      status.present? && (status >= 500 || UNAVAILABLE_STATUSES.include?(status))
    end

    def self.limited!(model, error)
      seconds = error.response&.dig(:headers, "retry-after").to_i
      seconds = DEFAULT_WAIT unless seconds.positive?
      Rails.logger.warn("ai_model.unavailable model=#{model} status=#{error.response_status.inspect} seconds=#{seconds}")
      Sidekiq.redis { |redis| redis.call("SET", KEY_PREFIX + model, "1", "EX", seconds) }
    end
  end
end
