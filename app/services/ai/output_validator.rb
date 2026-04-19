module Ai
  class OutputValidator
    ALLOWED_INTENTS = %w[product_intake faq unclear].freeze
    PRODUCT_REFERENCE_TYPES = %w[external_link instagram_reference text_reference image_only none].freeze

    JSON_SCHEMA = {
      type: "object",
      properties: {
        reply_text: { type: "string" },
        extracted_facts: {
          type: "object",
          properties: {
            intent: { type: "string" },
            faq_topic: { type: [ "string", "null" ] },
            product_reference_type: { type: "string" },
            product_reference_value: { type: [ "string", "null" ] },
            size: { type: [ "string", "null" ] },
            city: { type: [ "string", "null" ] },
            phone: { type: [ "string", "null" ] },
            customer_ready_for_followup: { type: "boolean" }
          },
          required: %w[intent faq_topic product_reference_type product_reference_value size city phone customer_ready_for_followup],
          additionalProperties: false
        }
      },
      required: %w[reply_text extracted_facts],
      additionalProperties: false
    }.freeze

    def initialize(llm:)
      parser = Langchain::OutputParsers::StructuredOutputParser.from_json_schema(JSON_SCHEMA)
      @parser = Langchain::OutputParsers::OutputFixingParser.from_llm(llm: llm, parser: parser)
      @format_instructions = parser.get_format_instructions
    end

    attr_reader :format_instructions

    def call(raw_text:)
      payload = parser.parse(raw_text.to_s)
      {
        "reply_text" => normalize_text(payload["reply_text"]),
        "extracted_facts" => normalize_extracted_facts(payload["extracted_facts"])
      }
    rescue StandardError => e
      Rails.logger.error("Assistant output validation failed: #{e.message}. raw=#{raw_text.to_s.truncate(500)}")
      fallback_payload
    end

    private

    attr_reader :parser

    def normalize_text(text)
      body = text.to_s.squish
      return fallback_payload["reply_text"] if body.blank?

      body.truncate(320)
    end

    def normalize_intent(intent)
      value = intent.to_s
      return value if ALLOWED_INTENTS.include?(value)

      "unclear"
    end

    def normalize_extracted_facts(value)
      source = value.is_a?(Hash) ? value.stringify_keys : {}
      {
        "intent" => normalize_intent(source["intent"]),
        "faq_topic" => source["faq_topic"].to_s.strip.presence,
        "product_reference_type" => normalize_reference_type(source["product_reference_type"]),
        "product_reference_value" => source["product_reference_value"].to_s.strip.presence,
        "size" => source["size"].to_s.strip.presence,
        "city" => source["city"].to_s.strip.presence,
        "phone" => source["phone"].to_s.strip.presence,
        "customer_ready_for_followup" => normalize_boolean(source["customer_ready_for_followup"])
      }
    end

    def normalize_reference_type(value)
      item = value.to_s
      PRODUCT_REFERENCE_TYPES.include?(item) ? item : "none"
    end

    def normalize_boolean(value)
      ActiveModel::Type::Boolean.new.cast(value)
    end

    def fallback_payload
      {
        "reply_text" => "Thanks for your message. Please share the product link or exact item reference so we can assist.",
        "extracted_facts" => {
          "intent" => "unclear",
          "faq_topic" => nil,
          "product_reference_type" => "none",
          "product_reference_value" => nil,
          "size" => nil,
          "city" => nil,
          "phone" => nil,
          "customer_ready_for_followup" => false
        }
      }
    end
  end
end
