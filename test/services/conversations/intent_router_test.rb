require "test_helper"

class ConversationsIntentRouterTest < ActiveSupport::TestCase
  test "classifies explicit human request with high score" do
    account = InstagramAccount.create!(ig_user_id: "acc_1", access_token: "token")
    contact = InstagramContact.create!(instagram_account: account, ig_scoped_user_id: "user_1")
    conversation = InstagramConversation.create!(instagram_account: account, instagram_contact: contact)

    result = Conversations::IntentRouter.new(
      message_text: "Can I speak to a sales rep? Also price and delivery please",
      conversation: conversation
    ).call

    assert_equal "asks_for_human", result[:intent]
    assert result[:signals][:asks_human]
    assert_operator result[:intent_score_delta], :>=, 5
  end
end
