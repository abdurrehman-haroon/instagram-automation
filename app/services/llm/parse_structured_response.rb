module Llm
  class ParseStructuredResponse
    REQUIRED_KEYS = Llm::StructuredResponseSchema::SCHEMA.keys.map(&:to_s).freeze

    def initialize(raw_text:)
      @raw_text = raw_text.to_s
    end

    def call
      parsed = parse_json_with_repair(raw_text)
      validated(parsed)
    rescue JSON::ParserError => e
      Rails.logger.error("LLM structured parse failed: #{e.message}. raw=#{raw_text.truncate(500)}")
      fallback_payload
    end

    private

    attr_reader :raw_text

    def parse_json_with_repair(text)
      extracted = extract_json_fragment(text)

      begin
        return JSON.parse(extracted)
      rescue JSON::ParserError
        repaired = attempt_repair(extracted)
        return JSON.parse(repaired) if repaired

        raise
      end
    end

    def extract_json_fragment(text)
      start_idx = text.index("{")
      raise JSON::ParserError, "No JSON object found" if start_idx.nil?

      end_idx = text.rindex("}")
      return text[start_idx..end_idx] if end_idx && end_idx > start_idx

      text[start_idx..]
    end

    def attempt_repair(fragment)
      candidate = fragment.dup
      80.times do
        repaired = close_brackets(candidate)
        begin
          JSON.parse(repaired)
          return repaired
        rescue JSON::ParserError
          candidate = candidate[0...-1]
          break if candidate.length < 2
        end
      end
      nil
    end

    def close_brackets(text)
      open_braces = text.count("{")
      close_braces = text.count("}")
      open_brackets = text.count("[")
      close_brackets = text.count("]")

      repaired = text.dup
      repaired << ("}" * [open_braces - close_braces, 0].max)
      repaired << ("]" * [open_brackets - close_brackets, 0].max)
      repaired
    end

    def validated(data)
      unless data.is_a?(Hash)
        Rails.logger.error("LLM response was not a JSON object: #{data.class}")
        return fallback_payload
      end

      missing = REQUIRED_KEYS - data.keys
      unless missing.empty?
        Rails.logger.warn("LLM response missing keys: #{missing.join(', ')}")
      end

      {
        "reply_text" => safe_text(data["reply_text"]),
        "intent" => data["intent"].to_s.presence || "faq",
        "customer_signals" => normalize_signals(data["customer_signals"]),
        "next_best_action" => data["next_best_action"].to_s.presence || "answer"
      }
    end

    def normalize_signals(value)
      payload = value.is_a?(Hash) ? value : {}
      {
        "human_requested" => truthy?(payload["human_requested"])
      }
    end

    def safe_text(text)
      body = text.to_s.strip
      return fallback_payload["reply_text"] if body.blank?

      body.truncate(320)
    end

    def truthy?(value)
      ActiveModel::Type::Boolean.new.cast(value)
    end

    def fallback_payload
      {
        "reply_text" => "Thanks for reaching out. A human sales rep can help you with exact details.",
        "intent" => "faq",
        "customer_signals" => {
          "human_requested" => false
        },
        "next_best_action" => "fallback_reply"
      }
    end
  end
end
