require "json"

module Ai
  # The shape of the one AI call per turn. Groq's strict mode guarantees it, so this only tidies the values.
  class OutputValidator
    class InvalidOutputError < StandardError; end

    LANGUAGES = %w[english urdu roman_urdu other].freeze
    WANTS_TO_BUY = %w[yes no unclear].freeze
    REFUSED = %w[none phone city purchase].freeze
    ASKED = %w[none product phone city other].freeze

    TEXT = { type: "string" }.freeze
    OPTIONAL_TEXT = { type: [ "string", "null" ] }.freeze

    PROPERTIES = {
      reply_text: TEXT,
      language: { type: "string", enum: LANGUAGES },
      product_reference: OPTIONAL_TEXT,
      wants_to_buy: { type: "string", enum: WANTS_TO_BUY },
      refused: { type: "string", enum: REFUSED },
      asked: { type: "string", enum: ASKED },
      wants_human: { type: "boolean" },
      inappropriate: { type: "boolean" },
      other_page: { type: "boolean" },
      existing_order: { type: "boolean" },
      city: OPTIONAL_TEXT,
      size: OPTIONAL_TEXT,
      image_description: OPTIONAL_TEXT,
      photo_item: OPTIONAL_TEXT,
      photo_price: OPTIONAL_TEXT,
      photo_currency: OPTIONAL_TEXT
    }.freeze

    RESPONSE_FORMAT = {
      type: "json_schema",
      json_schema: {
        name: "dm_turn",
        strict: true,
        schema: { type: "object", properties: PROPERTIES, required: PROPERTIES.keys.map(&:to_s), additionalProperties: false }
      }
    }.freeze

    # Facts for a fixed reply sent without the AI: nothing learned about the customer.
    def self.neutral_facts(language)
      {
        "language" => language, "product_reference" => nil, "wants_to_buy" => "unclear", "refused" => "none",
        "asked" => "none", "wants_human" => false, "inappropriate" => false, "other_page" => false,
        "existing_order" => false, "city" => nil, "size" => nil, "image_description" => nil,
        "photo_item" => nil, "photo_price" => nil, "photo_currency" => nil
      }
    end

    def self.call(raw_text)
      payload = JSON.parse(raw_text.to_s)
      # Workflow::ReplyGuardrails limits the length, ending on a full sentence.
      reply_text = payload["reply_text"].to_s.squish
      raise InvalidOutputError, "AI reply is blank" if reply_text.blank?

      {
        "reply_text" => reply_text,
        "facts" => {
          "language" => LANGUAGES.include?(payload["language"]) ? payload["language"] : "other",
          "product_reference" => payload["product_reference"].to_s.squish.presence,
          "wants_to_buy" => WANTS_TO_BUY.include?(payload["wants_to_buy"]) ? payload["wants_to_buy"] : "unclear",
          "refused" => REFUSED.include?(payload["refused"]) ? payload["refused"] : "none",
          "asked" => ASKED.include?(payload["asked"]) ? payload["asked"] : "none",
          "wants_human" => payload["wants_human"] == true,
          "inappropriate" => payload["inappropriate"] == true,
          "other_page" => payload["other_page"] == true,
          "existing_order" => payload["existing_order"] == true,
          "city" => payload["city"].to_s.squish.presence,
          "size" => payload["size"].to_s.squish.presence,
          "image_description" => payload["image_description"].to_s.squish.truncate(200).presence,
          "photo_item" => payload["photo_item"].to_s.squish.truncate(80).presence,
          "photo_price" => payload["photo_price"].to_s.squish.presence,
          "photo_currency" => payload["photo_currency"].to_s.squish.upcase.presence
        }
      }
    rescue JSON::ParserError => e
      raise InvalidOutputError, "AI output is not JSON: #{e.message}"
    end
  end
end
