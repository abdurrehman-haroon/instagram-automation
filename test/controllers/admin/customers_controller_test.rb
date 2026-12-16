require "test_helper"

class CustomersControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
    @contact = InstagramContact.create!(ig_scoped_user_id: "customer-1", username: "buyer_user", city: "Karachi")
    @conversation = InstagramConversation.create!(instagram_contact: @contact, last_message_at: Time.current, summary: "Wanted a grey beanie.")
  end

  test "index searches customers and shows their counts" do
    lead = @conversation.open_lead!
    lead.customer_items.create!(instagram_contact: @contact, instagram_conversation: @conversation, number: 1, source: "description", name: "Beanie")
    InstagramContact.create!(ig_scoped_user_id: "customer-2", username: "someone_else")

    get admin_customers_path(q: "Karachi")

    assert_response :success
    assert_includes response.body, "buyer_user"
    assert_not_includes response.body, "someone_else"
  end

  test "show lists leads, items, the summary and recent comments" do
    lead = @conversation.open_lead!
    lead.customer_items.create!(instagram_contact: @contact, instagram_conversation: @conversation, number: 1, source: "description", name: "Beanie")
    InstagramComment.create!(comment_id: "comment-1", role: "customer", instagram_contact: @contact, comment_text: "price please",
      status: InstagramComment.status_by_slug!("comment_reply_skipped"))

    get admin_customer_path(@contact)

    assert_response :success
    assert_includes response.body, "Beanie"
    assert_includes response.body, "Wanted a grey beanie."
    assert_includes response.body, "price please"
  end

  test "details can be edited, and the customer deleted with their chat" do
    get edit_admin_customer_path(@contact)
    assert_response :success

    patch admin_customer_path(@contact), params: { instagram_contact: { phone_number: "03000000000", address: "House 1, Street 2", language: "roman_urdu" } }
    @contact.reload
    assert_equal [ "03000000000", "House 1, Street 2", "roman_urdu" ], [ @contact.phone_number, @contact.address, @contact.language ]
    assert @contact.details_updated_at

    patch admin_customer_path(@contact), params: { instagram_contact: { language: "french" } }
    assert_response :unprocessable_entity

    delete admin_customer_path(@contact)
    assert_redirected_to admin_customers_path
    assert_not InstagramConversation.exists?(@conversation.id)
  end
end
