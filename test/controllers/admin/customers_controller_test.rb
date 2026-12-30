require "test_helper"

class CustomersControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
    @contact = InstagramContact.create!(ig_scoped_user_id: "customer-1", username: "buyer_user", city: "Karachi")
    @conversation = InstagramConversation.create!(instagram_contact: @contact, last_message_at: Time.current, summary: "Wanted a grey beanie.")
  end

  test "the old customer pages send people to the chat" do
    get admin_customers_path(q: "Karachi")
    assert_redirected_to admin_instagram_conversations_path(q: "Karachi")

    get admin_customer_path(@contact)
    assert_redirected_to admin_instagram_conversation_path(@conversation)

    commenter = InstagramContact.create!(ig_scoped_user_id: "commenter-1")
    get admin_customer_path(commenter)
    assert_redirected_to admin_instagram_comments_path(sender_id: "commenter-1")
  end

  test "the chat shows past visits, items, the summary and recent comments" do
    past = @conversation.open_lead!
    past.customer_items.create!(instagram_contact: @contact, instagram_conversation: @conversation, number: 1, source: "description", name: "Beanie", status: "wants")
    past.close!
    InstagramComment.create!(comment_id: "comment-1", role: "customer", instagram_contact: @contact, comment_text: "price please",
      status: InstagramComment.status_by_slug!("comment_reply_skipped"))
    @conversation.open_lead!

    get admin_instagram_conversation_path(@conversation)

    assert_response :success
    assert_includes response.body, "Past visits"
    assert_includes response.body, "Beanie"
    assert_includes response.body, "Wanted a grey beanie."
    assert_includes response.body, "price please"
    assert_select "form[action=?]", admin_customer_path(@contact)
  end

  test "details can be edited, and the customer deleted with their chat" do
    get edit_admin_customer_path(@contact)
    assert_response :success

    patch admin_customer_path(@contact), params: { instagram_contact: { phone_number: "03000000000", address: "House 1, Street 2", language: "roman_urdu" } }
    assert_redirected_to admin_instagram_conversation_path(@conversation)
    @contact.reload
    assert_equal [ "03000000000", "House 1, Street 2", "roman_urdu" ], [ @contact.phone_number, @contact.address, @contact.language ]
    assert @contact.details_updated_at
    assert_equal({ "city" => "bot", "phone_number" => "team", "address" => "team", "language" => "team" }, @contact.details_by)

    # The form on the chat page sends every field. The untouched ones stay as they were.
    @contact.update!(address: "House 2\nLahore")
    patch update_contact_admin_instagram_conversation_path(@conversation), params: { instagram_contact: { phone_number: "", city: "Karachi", address: "House 2\r\nLahore" } }
    assert_equal({ "city" => "bot", "address" => "bot", "language" => "team" }, @contact.reload.details_by)
    get admin_instagram_conversation_path(@conversation)
    assert_select "label .ui-source", text: "Bot"

    patch admin_customer_path(@contact), params: { instagram_contact: { language: "french" } }
    assert_response :unprocessable_entity

    delete admin_customer_path(@contact)
    assert_redirected_to admin_instagram_conversations_path
    assert_not InstagramConversation.exists?(@conversation.id)
  end
end
