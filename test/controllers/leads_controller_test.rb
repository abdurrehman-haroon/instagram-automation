require "test_helper"

class LeadsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
  end

  test "index lists leads and links to conversation pages" do
    contact = InstagramContact.create!(
      ig_scoped_user_id: "lead-contact",
      username: "lead_user",
      phone_number: "0300",
      city: "Lahore"
    )
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)
    create_comment!(instagram_contact: contact, comment_id: "lead-comment-1", comment_text: "lead row comment")

    get leads_path

    assert_response :success
    assert_includes response.body, "Leads"
    assert_includes response.body, "@lead_user"
    assert_includes response.body, "Lahore"
    assert_select "a[href=?]", instagram_conversation_path(conversation), text: "Open"
    assert_select "label[for=?]", "lead-comments-modal-#{conversation.id}", text: "1 comment"
    assert_select ".static-modal", minimum: 1
    assert_includes response.body, "Recent Comments"
    assert_includes response.body, "Latest comments linked to this lead."
    assert_includes response.body, "lead row comment"
    assert_includes response.body, "Open full comment"
  end

  test "comments modal shows empty state for lead with no comments" do
    contact = InstagramContact.create!(ig_scoped_user_id: "empty-lead", username: "empty_user")
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)

    get leads_path

    assert_response :success
    assert_select "label[for=?]", "lead-comments-modal-#{conversation.id}", text: "0 comments"
    assert_includes response.body, "No linked comments"
    assert_includes response.body, "Comments from this lead will appear here once received."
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
