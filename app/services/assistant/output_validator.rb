module Assistant
  class OutputValidator
    ALLOWED_INTENTS = %w[
      greeting
      faq
      product_inquiry
      pricing_request
      financing_request
      location_showroom_request
      asks_for_human
      complaint
      spam
    ].freeze

    ALLOWED_STATUS_SLUGS = %w[active closed].freeze
    ALLOWED_DISPOSITION_SLUGS = %w[
      general
      greeting
      faq
      product_inquiry
      pricing_request
      financing_request
      location_request
      human_request
      complaint
      spam
    ].freeze

    JSON_SCHEMA = {
      type: "object",
      properties: {
        reply_text: { type: "string" },
        intent: { type: "string" },
        status_slug: { type: "string" },
        disposition_slug: { type: "string" },
        used_tools: { type: "array", items: { type: "string" } },
        notes: { type: %w[string null] }
      },
      required: %w[reply_text intent],
      additionalProperties: false
    }.freeze

    FALLBACK_BY_INTENT = {
      "greeting" => "greeting",
      "faq" => "faq",
      "product_inquiry" => "product_inquiry",
      "pricing_request" => "pricing_request",
      "financing_request" => "financing_request",
      "location_showroom_request" => "location_request",
      "asks_for_human" => "human_request",
      "complaint" => "complaint",
      "spam" => "spam"
    }.freeze

    def initialize(llm:)
      parser = Langchain::OutputParsers::StructuredOutputParser.from_json_schema(JSON_SCHEMA)
      @parser = Langchain::OutputParsers::OutputFixingParser.from_llm(llm: llm, parser: parser)
      @format_instructions = parser.get_format_instructions
    end

    attr_reader :format_instructions

    def call(raw_text:)
      payload = parser.parse(raw_text.to_s)
      intent = normalize_intent(payload["intent"])

      {
        "reply_text" => normalize_text(payload["reply_text"]),
        "intent" => intent,
        "status_slug" => normalize_status_slug(payload["status_slug"], intent: intent),
        "disposition_slug" => normalize_disposition_slug(payload["disposition_slug"], intent: intent),
        "used_tools" => Array(payload["used_tools"]).map(&:to_s).reject(&:blank?).uniq,
        "notes" => payload["notes"].to_s.presence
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

      "faq"
    end

    def normalize_status_slug(status_slug, intent:)
      value = status_slug.to_s
      return value if ALLOWED_STATUS_SLUGS.include?(value)

      intent == "spam" ? "closed" : "active"
    end

    def normalize_disposition_slug(disposition_slug, intent:)
      value = disposition_slug.to_s
      return value if ALLOWED_DISPOSITION_SLUGS.include?(value)

      FALLBACK_BY_INTENT.fetch(intent, "general")
    end

    def fallback_payload
      {
        "reply_text" => "Thanks for your message. A team member can help with exact details.",
        "intent" => "faq",
        "status_slug" => "active",
        "disposition_slug" => "faq",
        "used_tools" => [],
        "notes" => "validator_fallback"
      }
    end
  end
end
