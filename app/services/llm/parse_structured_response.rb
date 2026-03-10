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

    def extract_json(text)
      start_idx = text.index("{")
      end_idx = text.rindex("}")
      raise JSON::ParserError, "No JSON object found" if start_idx.nil? || end_idx.nil? || end_idx <= start_idx

      text[start_idx..end_idx]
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
        "lead_temperature" => normalize_lead_temperature(data["lead_temperature"]),
        "customer_signals" => normalize_signals(data["customer_signals"]),
        "should_escalate" => truthy?(data["should_escalate"]),
        "escalation_reason" => data["escalation_reason"],
        "next_best_action" => data["next_best_action"].to_s.presence || "answer_and_qualify",
        "unanswered_questions" => Array(data["unanswered_questions"]).map(&:to_s).reject(&:blank?).first(5),
        "state_updates" => normalize_state_updates(data["state_updates"])
      }
    end

    def normalize_lead_temperature(value)
      raw = value.to_s.downcase
      raw = raw.split("|").first.to_s.strip if raw.include?("|")
      return raw if %w[unknown warm hot qualified].include?(raw)

      "unknown"
    end

    def normalize_signals(value)
      payload = value.is_a?(Hash) ? value : {}
      {
        "budget_mentioned" => truthy?(payload["budget_mentioned"]),
        "timeline_mentioned" => truthy?(payload["timeline_mentioned"]),
        "human_requested" => truthy?(payload["human_requested"])
      }
    end

    def normalize_state_updates(value)
      payload = value.is_a?(Hash) ? value : {}
      {
        "product_of_interest" => payload["product_of_interest"],
        "budget" => payload["budget"],
        "timeline_to_buy" => payload["timeline_to_buy"],
        "location" => payload["location"],
        "financing_interest" => payload["financing_interest"]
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
        "lead_temperature" => "unknown",
        "customer_signals" => {
          "budget_mentioned" => false,
          "timeline_mentioned" => false,
          "human_requested" => false
        },
        "should_escalate" => true,
        "escalation_reason" => "llm_parse_failure",
        "next_best_action" => "fallback_handoff",
        "unanswered_questions" => [],
        "state_updates" => {
          "product_of_interest" => nil,
          "budget" => nil,
          "timeline_to_buy" => nil,
          "location" => nil,
          "financing_interest" => nil
        }
      }
    end
  end
end
