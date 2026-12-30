module Ai
  # Reads the items a customer describes in words, such as "3 Velvet foundations in 22N". The reply's AI sometimes asks for
  # the link and forgets to report the item, and then the quantity and shade would be lost. Called only then.
  class DescribedItems
    PROMPT = <<~TEXT.freeze
      List the products the customer says they want in this message to a shop. The message may be in English, Urdu or Roman Urdu.
      - name: the product in a few of the customer's own words, without the quantity, size or shade.
      - size: the size, colour or shade they gave, else null.
      - quantity: how many they want, else null. A volume or size ("50ml", "size 8") is not a quantity.
      Only list a specific product. "I want to order", "this one" or a greeting names none: return an empty list.
    TEXT
    FORMAT = {
      type: "json_schema",
      json_schema: {
        name: "described_items", strict: true,
        schema: { type: "object", properties: { items: Ai::OutputValidator::PROPERTIES.fetch(:new_items) }, required: %w[items], additionalProperties: false }
      }
    }.freeze
    MIN_WORDS = 3

    def call(text)
      return [] if text.scan(/[\p{L}\p{M}\p{N}]+/).size < MIN_WORDS

      # An item whose name isn't in their words is made up.
      Ai::OutputValidator.new_items(ask_ai(text).to_h["items"]).select { |item| (words(item["name"]) & words(text)).any? }
    end

    private

    def words(text)
      text.downcase.scan(/[\p{L}\p{M}\p{N}]{3,}/).map { |word| word.delete_suffix("s") }
    end

    # Its own method so tests never ask the AI.
    def ask_ai(text)
      model = Ai::LlmFactory.build[:text_models].find { |candidate| Ai::ModelLimits.available?(candidate.name) }
      return if model.nil?

      response = model.llm.chat(
        messages: [ { role: "system", content: PROMPT }, { role: "user", content: text.truncate(500) } ],
        model: model.id, response_format: FORMAT, **model.chat_options
      )
      JSON.parse(response.chat_completion)
    rescue Faraday::Error, JSON::ParserError => e
      Ai::ModelLimits.limited!(model.name, e) if e.is_a?(Faraday::Error) && Ai::ModelLimits.unavailable?(e)
      Rails.logger.warn("described_items.failed model=#{model&.name} error=#{e.class}")
      nil
    end
  end
end
