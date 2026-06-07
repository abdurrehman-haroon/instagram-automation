require "test_helper"

class InstagramConversationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
  end

  test "show displays five recent comments for the conversation lead" do
    contact = InstagramContact.create!(ig_scoped_user_id: "conversation-contact", username: "buyer_user")
    other_contact = InstagramContact.create!(ig_scoped_user_id: "other-contact", username: "other_user")
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)

    6.times do |index|
      create_comment!(
        instagram_contact: contact,
        comment_id: "contact-comment-#{index}",
        comment_text: "linked contact comment #{index}",
        created_at: (index + 1).minutes.ago
      )
    end
    create_comment!(
      instagram_contact: other_contact,
      comment_id: "other-comment",
      comment_text: "other contact comment",
      created_at: Time.current
    )

    get instagram_conversation_path(conversation)

    assert_response :success
    assert_includes response.body, "Recent Comments"
    assert_includes response.body, "linked contact comment 0"
    assert_includes response.body, "linked contact comment 4"
    assert_not_includes response.body, "linked contact comment 5"
    assert_not_includes response.body, "other contact comment"
    assert_includes response.body, "conversation-contact"
    assert_includes response.body, "@buyer_user"
    assert_select "label[for^=comment-modal-]", minimum: 5, text: "Open"
    assert_select ".static-modal", minimum: 5
    assert_includes response.body, "Open full comment"
  end

  private

  def create_comment!(attributes)
    InstagramComment.create!(
      {
        comment_id: "comment-#{SecureRandom.hex(4)}",
        role: "customer",
        status: InstagramComment.status_by_slug!("comment_reply_skipped")
      }.merge(attributes)
    )
  end
end
