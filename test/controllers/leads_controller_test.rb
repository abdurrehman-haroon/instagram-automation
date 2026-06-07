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
    create_comment!(instagram_contact: contact, comment_id: "lead-comment-1")

    get leads_path

    assert_response :success
    assert_includes response.body, "Leads"
    assert_includes response.body, "@lead_user"
    assert_includes response.body, "Lahore"
    assert_select "a[href=?]", instagram_conversation_path(conversation), text: "Open"
    assert_includes response.body, "1"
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
