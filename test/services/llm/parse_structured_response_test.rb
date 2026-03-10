require "test_helper"

class LlmParseStructuredResponseTest < ActiveSupport::TestCase
  test "parses valid json payload" do
    raw = <<~JSON
      {
        "reply_text":"Sure, I can help. What budget range are you considering?",
        "intent":"pricing_request",
        "lead_temperature":"warm",
        "customer_signals":{"budget_mentioned":true,"timeline_mentioned":false,"human_requested":false},
        "should_escalate":false,
        "escalation_reason":null,
        "next_best_action":"qualify_budget",
        "unanswered_questions":["exact stock"],
        "state_updates":{"product_of_interest":"Model X","budget":"40-45 lakh","timeline_to_buy":null,"location":null,"financing_interest":false}
      }
    JSON

    parsed = Llm::ParseStructuredResponse.new(raw_text: raw).call

    assert_equal "pricing_request", parsed["intent"]
    assert_equal false, parsed["should_escalate"]
    assert_equal "Model X", parsed.dig("state_updates", "product_of_interest")
  end

  test "falls back on invalid json" do
    parsed = Llm::ParseStructuredResponse.new(raw_text: "not-json").call

    assert_equal true, parsed["should_escalate"]
    assert_equal "fallback_handoff", parsed["next_best_action"]
    assert parsed["reply_text"].present?
  end
end
