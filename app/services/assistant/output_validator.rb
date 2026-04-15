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
      high_intent_buyer
      support
      unknown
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
      resolved
    ].freeze

    NEXT_GOALS = %w[
      capture_product_context
      discuss_pricing
      discuss_delivery
      discuss_charges
      confirm_purchase_intent
      collect_phone
      collect_city
      handoff
    ].freeze

    JSON_SCHEMA = {
      type: "object",
      properties: {
        reply_text: { type: "string" },
        intent: { type: "string" },
        checkpoint_updates: {
          type: "object",
          properties: {
            pricing_discussed: { type: "boolean" },
            delivery_discussed: { type: "boolean" },
            charges_discussed: { type: "boolean" },
            purchase_intent_confirmed: { type: "boolean" }
          },
          required: %w[pricing_discussed delivery_discussed charges_discussed purchase_intent_confirmed],
          additionalProperties: false
        },
        next_goal: { type: "string" },
        contact_request: {
          type: "object",
          properties: {
            request_phone: { type: "boolean" },
            request_city: { type: "boolean" },
            city_quick_replies: { type: "boolean" }
          },
          required: %w[request_phone request_city city_quick_replies],
          additionalProperties: false
        },
        handoff_ready: { type: "boolean" }
      },
      required: %w[reply_text intent checkpoint_updates next_goal contact_request handoff_ready],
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
      "spam" => "spam",
      "high_intent_buyer" => "product_inquiry",
      "support" => "general",
      "unknown" => "general"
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
        "status_slug" => normalize_status_slug(intent: intent),
        "disposition_slug" => normalize_disposition_slug(intent: intent),
        "checkpoint_updates" => normalize_checkpoint_updates(payload["checkpoint_updates"]),
        "next_goal" => normalize_next_goal(payload["next_goal"]),
        "contact_request" => normalize_contact_request(payload["contact_request"]),
        "handoff_ready" => normalize_boolean(payload["handoff_ready"])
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

      "unknown"
    end

    def normalize_status_slug(intent:)
      intent == "spam" ? "closed" : "active"
    end

    def normalize_disposition_slug(intent:)
      value = FALLBACK_BY_INTENT.fetch(intent, "general")
      return value if ALLOWED_DISPOSITION_SLUGS.include?(value)

      "general"
    end

    def normalize_checkpoint_updates(value)
      source = value.is_a?(Hash) ? value.stringify_keys : {}
      {
        "pricing_discussed" => normalize_boolean(source["pricing_discussed"]),
        "delivery_discussed" => normalize_boolean(source["delivery_discussed"]),
        "charges_discussed" => normalize_boolean(source["charges_discussed"]),
        "purchase_intent_confirmed" => normalize_boolean(source["purchase_intent_confirmed"])
      }
    end

    def normalize_next_goal(value)
      goal = value.to_s
      return goal if NEXT_GOALS.include?(goal)

      "capture_product_context"
    end

    def normalize_contact_request(value)
      source = value.is_a?(Hash) ? value.stringify_keys : {}
      {
        "request_phone" => normalize_boolean(source["request_phone"]),
        "request_city" => normalize_boolean(source["request_city"]),
        "city_quick_replies" => normalize_boolean(source["city_quick_replies"])
      }
    end

    def normalize_boolean(value)
      ActiveModel::Type::Boolean.new.cast(value)
    end

    def fallback_payload
      {
        "reply_text" => "Thanks for your message. A team member can help with exact details.",
        "intent" => "unknown",
        "status_slug" => "active",
        "disposition_slug" => "general",
        "checkpoint_updates" => {
          "pricing_discussed" => false,
          "delivery_discussed" => false,
          "charges_discussed" => false,
          "purchase_intent_confirmed" => false
        },
        "next_goal" => "capture_product_context",
        "contact_request" => {
          "request_phone" => false,
          "request_city" => false,
          "city_quick_replies" => false
        },
        "handoff_ready" => false
      }
    end
  end
end
