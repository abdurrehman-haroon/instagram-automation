module Config
  module JsonParsing
    extend ActiveSupport::Concern

    private

    def parse_json_object!(raw, field_name:, fallback:)
      parse_json_value!(
        raw,
        field_name: field_name,
        fallback: fallback,
        expected_class: Hash,
        expected_name: "object"
      )
    end

    def parse_json_array!(raw, field_name:, fallback:)
      parse_json_value!(
        raw,
        field_name: field_name,
        fallback: fallback,
        expected_class: Array,
        expected_name: "array"
      )
    end

    def parse_json_value!(raw, field_name:, fallback:, expected_class:, expected_name:)
      parsed = raw.present? ? JSON.parse(raw) : fallback
      return parsed if parsed.is_a?(expected_class)

      json_parse_target.errors.add(field_name, "must be a JSON #{expected_name}")
      fallback
    rescue JSON::ParserError => e
      json_parse_target.errors.add(field_name, "contains invalid JSON: #{e.message}")
      fallback
    end
  end
end
