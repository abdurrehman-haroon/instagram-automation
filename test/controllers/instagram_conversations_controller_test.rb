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

  test "show lists latest message first" do
    contact = InstagramContact.create!(ig_scoped_user_id: "ordered-conversation-contact")
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)
    old_message = create_message!(
      conversation: conversation,
      content: "oldest visible message",
      received_at: 2.hours.ago
    )
    new_message = create_message!(
      conversation: conversation,
      content: "latest visible message",
      received_at: 1.hour.ago
    )

    get instagram_conversation_path(conversation)

    assert_response :success
    assert response.body.index(new_message.content) < response.body.index(old_message.content)
  end

  private

  def create_message!(conversation:, content:, received_at:)
    InstagramMessage.create!(
      instagram_contact: conversation.instagram_contact,
      instagram_conversation: conversation,
      direction: "inbound",
      role: "customer",
      platform_message_id: "mid-#{SecureRandom.hex(4)}",
      content: content,
      status: InstagramMessage.status_by_slug!("message_received"),
      received_at: received_at
    )
  end
end
