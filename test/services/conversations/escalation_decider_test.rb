require "test_helper"

class ConversationsEscalationDeciderTest < ActiveSupport::TestCase
  test "escalates on explicit human request" do
    account = InstagramAccount.create!(ig_user_id: "acc_2", access_token: "token")
    contact = InstagramContact.create!(instagram_account: account, ig_scoped_user_id: "user_2")
    conversation = InstagramConversation.create!(instagram_account: account, instagram_contact: contact, status: "active")
    memory = ConversationMemory.create!(instagram_conversation: conversation, intent_score: 1)
    context = BusinessContext.create!(instagram_account: account, page_account_id: "page_1")

    result = Conversations::EscalationDecider.new(
      conversation: conversation,
      memory: memory,
      routing_result: { "intent" => "asks_for_human", "intent_score_delta" => 2, "signals" => { asks_human: true } },
      llm_result: { "customer_signals" => { "human_requested" => true }, "should_escalate" => false },
      business_context: context
    ).call

    assert_equal true, result["should_escalate"]
    assert_equal "explicit_human_request", result["reason"]
  end
end
