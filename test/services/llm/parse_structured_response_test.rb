require "test_helper"

class LlmParseStructuredResponseTest < ActiveSupport::TestCase
  test "parses valid json payload" do
    raw = <<~JSON
      {
        "reply_text":"Sure, I can help. What budget range are you considering?",
        "intent":"pricing_request",
        "customer_signals":{"human_requested":false},
        "next_best_action":"qualify_need"
      }
    JSON

    parsed = Llm::ParseStructuredResponse.new(raw_text: raw).call

    assert_equal "pricing_request", parsed["intent"]
    assert_equal false, parsed.dig("customer_signals", "human_requested")
    assert_equal "qualify_need", parsed["next_best_action"]
  end

  test "falls back on invalid json" do
    parsed = Llm::ParseStructuredResponse.new(raw_text: "not-json").call

    assert_equal "fallback_reply", parsed["next_best_action"]
    assert parsed["reply_text"].present?
  end
end
