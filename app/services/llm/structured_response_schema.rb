module Llm
  module StructuredResponseSchema
    SCHEMA = {
      reply_text: "string",
      intent: "string",
      customer_signals: {
        human_requested: "boolean"
      },
      next_best_action: "string"
    }.freeze
  end
end
