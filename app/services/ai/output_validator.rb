require "json"

module Ai
  # The shape of the one AI call per turn. Groq's strict mode guarantees it, so this only tidies the values.
  class OutputValidator
    class InvalidOutputError < StandardError; end

    LANGUAGES = %w[english urdu roman_urdu other].freeze
    WANTS_TO_BUY = %w[yes no unclear].freeze
    REFUSED = %w[none phone city address purchase].freeze
    ASKED = %w[none product more_items phone city address confirm other].freeze
    TOPICS = %w[shop browsing pictures personal off_topic frustrated].freeze

    TEXT = { type: "string" }.freeze
    OPTIONAL_TEXT = { type: [ "string", "null" ] }.freeze
    ITEM_NUMBERS = { type: "array", items: { type: "integer" } }.freeze

    NEW_ITEMS = {
      type: "array",
      items: { type: "object", properties: { name: TEXT, size: OPTIONAL_TEXT, quantity: { type: [ "integer", "null" ] } },
        required: %w[name size quantity], additionalProperties: false }
    }.freeze
    # The name isn't used, but models that write it next to the number fill this in far more reliably.
    ITEM_SIZES = {
      type: "array",
      items: { type: "object", properties: { item: { type: "integer" }, name: TEXT, size: OPTIONAL_TEXT, quantity: { type: [ "integer", "null" ] } }, required: %w[item name size quantity], additionalProperties: false }
    }.freeze

    MAX_QUANTITY = 100

    PROPERTIES = {
      reply_text: TEXT,
      # Early in the answer: further down, models often left them empty while their reply repeated the shade.
      new_items: NEW_ITEMS,
      sizes: ITEM_SIZES,
      language: { type: "string", enum: LANGUAGES },
      wants_to_buy: { type: "string", enum: WANTS_TO_BUY },
      order_ok: { type: "boolean" },
      wants_items: ITEM_NUMBERS,
      declined_items: ITEM_NUMBERS,
      refused: { type: "string", enum: REFUSED },
      asked: { type: "string", enum: ASKED },
      use_saved_details: { type: "boolean" },
      wants_human: { type: "boolean" },
      inappropriate: { type: "boolean" },
      other_page: { type: "boolean" },
      existing_order: { type: "boolean" },
      topic: { type: "string", enum: TOPICS },
      city: OPTIONAL_TEXT,
      address: OPTIONAL_TEXT,
      link_for_item: { type: [ "integer", "null" ] },
      image_description: OPTIONAL_TEXT,
      photo_product: { type: "boolean" },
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
        "language" => language, "new_items" => [], "wants_to_buy" => "unclear", "wants_items" => [], "declined_items" => [], "refused" => "none",
        "asked" => "none", "use_saved_details" => false, "wants_human" => false, "inappropriate" => false, "other_page" => false,
        "existing_order" => false, "topic" => "shop", "city" => nil, "address" => nil, "sizes" => [], "quantities" => [], "order_ok" => false, "link_for_item" => nil,
        "image_description" => nil, "photo_product" => false, "photo_item" => nil, "photo_price" => nil, "photo_currency" => nil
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
          "new_items" => new_items(payload["new_items"]),
          "wants_to_buy" => WANTS_TO_BUY.include?(payload["wants_to_buy"]) ? payload["wants_to_buy"] : "unclear",
          "wants_items" => item_numbers(payload["wants_items"]),
          "declined_items" => item_numbers(payload["declined_items"]),
          # Next to the list fields, models sometimes answer ["phone"] instead of "phone".
          "refused" => Array(payload["refused"]).find { |value| REFUSED.include?(value) } || "none",
          "asked" => ASKED.include?(payload["asked"]) ? payload["asked"] : "none",
          "use_saved_details" => payload["use_saved_details"] == true,
          "wants_human" => payload["wants_human"] == true,
          "inappropriate" => payload["inappropriate"] == true,
          "other_page" => payload["other_page"] == true,
          "existing_order" => payload["existing_order"] == true,
          "topic" => TOPICS.include?(payload["topic"]) ? payload["topic"] : "shop",
          "city" => payload["city"].to_s.squish.presence,
          "address" => payload["address"].to_s.squish.truncate(300).presence,
          "sizes" => item_sizes(payload["sizes"]),
          "quantities" => item_quantities(payload["sizes"]),
          "order_ok" => payload["order_ok"] == true,
          "link_for_item" => item_numbers(payload["link_for_item"]).first,
          "image_description" => payload["image_description"].to_s.squish.truncate(200).presence,
          "photo_product" => payload["photo_product"] == true,
          "photo_item" => payload["photo_item"].to_s.squish.truncate(80).presence,
          "photo_price" => payload["photo_price"].to_s.squish.presence,
          "photo_currency" => payload["photo_currency"].to_s.squish.upcase.presence
        }
      }
    rescue JSON::ParserError => e
      raise InvalidOutputError, "AI output is not JSON: #{e.message}"
    end

    def self.item_sizes(value)
      Array(value).grep(Hash).filter_map do |entry|
        number = item_numbers(entry["item"]).first
        size = text(entry["size"])
        { "item" => number, "size" => size } if number && size
      end.first(10)
    end

    def self.item_quantities(value)
      Array(value).grep(Hash).filter_map do |entry|
        number = item_numbers(entry["item"]).first
        count = quantity(entry["quantity"])
        { "item" => number, "quantity" => count } if number && count
      end.first(10)
    end

    def self.quantity(value)
      count = Integer(value, exception: false)
      count if count&.between?(1, MAX_QUANTITY)
    end

    def self.new_items(value)
      Array(value).grep(Hash).filter_map do |entry|
        name = text(entry["name"])
        { "name" => name, "size" => text(entry["size"]), "quantity" => quantity(entry["quantity"]) } if name
      end.first(5)
    end

    def self.text(value)
      value = value.to_s.squish.truncate(80)
      value unless value.match?(Workflow::FactsCheck::EMPTY_WORDS)
    end

    def self.item_numbers(value)
      Array(value).filter_map { |number| Integer(number, exception: false) }.select(&:positive?).uniq.first(10)
    end
  end
end
