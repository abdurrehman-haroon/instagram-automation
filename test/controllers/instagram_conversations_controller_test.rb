require "test_helper"

class InstagramConversationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
  end

  test "show displays lead identity without recent comments block" do
    contact = InstagramContact.create!(ig_scoped_user_id: "conversation-contact", username: "buyer_user")
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)

    get instagram_conversation_path(conversation)

    assert_response :success
    assert_includes response.body, "conversation-contact"
    assert_includes response.body, "@buyer_user"
    assert_not_includes response.body, "Recent Comments"
  end
end
