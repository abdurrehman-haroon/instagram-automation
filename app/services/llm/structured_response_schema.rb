module Llm
  module StructuredResponseSchema
    SCHEMA = {
      reply_text: "string",
      intent: "string",
      lead_temperature: "unknown|warm|hot|qualified",
      customer_signals: {
        budget_mentioned: "boolean",
        timeline_mentioned: "boolean",
        human_requested: "boolean"
      },
      should_escalate: "boolean",
      escalation_reason: "string|null",
      next_best_action: "string",
      unanswered_questions: ["string"],
      state_updates: {
        product_of_interest: "string|null",
        budget: "string|null",
        timeline_to_buy: "string|null",
        location: "string|null",
        financing_interest: "boolean|null"
      }
    }.freeze
  end
end
