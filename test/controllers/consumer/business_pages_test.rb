require "test_helper"

# The business login's pages: leads, items, chats, customers, knowledge and buttons.
class Consumer::BusinessPagesTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account(owner_user)
    @contact = InstagramContact.create!(ig_scoped_user_id: "business-page-user", username: "buyer_user", city: "Lahore")
    @conversation = InstagramConversation.create!(instagram_contact: @contact, last_message_at: Time.current)
    @lead = @conversation.open_lead!
    @lead.update!(stage: "ready", ready_at: Time.current)
    @item = @lead.customer_items.create!(instagram_contact: @contact, instagram_conversation: @conversation, number: 1,
      source: "link", order_type: "custom", name: "Wool Scarf", price: 35, currency: "GBP", status: "wants")
  end

  test "home shows ready leads, and every page opens" do
    get root_path
    assert_response :success
    assert_includes response.body, "Wool Scarf"

    [ leads_path, lead_path(@lead), edit_lead_item_path(@lead, @item), edit_customer_path(@contact),
      conversations_path, conversation_path(@conversation), knowledge_path, new_knowledge_entry_path(kind: "faqs"), quick_replies_path ].each do |path|
      get path
      assert_response :success, path
    end
  end

  test "both home pages show where customers stop, for the chosen period" do
    create_dm!(@conversation, "customer", "I want the scarf")

    get root_path(days: 7)
    assert_select "#journey svg path", 1
    assert_select "#journey li", 7
    assert_includes response.body, "0 of 1 customer confirmed an order"
    assert_select "#journey a[aria-current=true]", "7 days"
    assert_includes response.body, "Saw their order"

    sign_in_account(admin_user)
    get admin_root_path
    assert_select "#journey a[aria-current=true]", "30 days"
  end

  test "a chat that looks personal is asked about on Home, and leaves the lists once marked" do
    @contact.update!(maybe_personal_at: Time.current)
    get root_path
    assert_select "#maybe-personal li", 1

    patch mark_personal_conversation_path(@conversation), headers: { "HTTP_REFERER" => root_url }
    assert_redirected_to root_url
    follow_redirect!
    assert_select "#maybe-personal", 0

    get conversations_path
    assert_select "a[href='#{conversation_path(@conversation)}']", 0
    get leads_path
    assert_select "a[href='#{lead_path(@lead)}']", 0
    get conversations_path(personal: 1)
    assert_select "a[href='#{conversation_path(@conversation)}']", 1

    get conversation_path(@conversation)
    assert_includes response.body, "never writes here"
    patch mark_customer_conversation_path(@conversation)
    assert_equal "customer", @contact.reload.kind
    get leads_path
    assert_select "a[href='#{lead_path(@lead)}']"
  end

  test "a test chat is listed under Tests, and nowhere customers are" do
    patch mark_test_conversation_path(@conversation)
    follow_redirect!
    assert_includes response.body, "A test chat"

    chat = "a[href='#{conversation_path(@conversation)}']"
    [ conversations_path, conversations_path(personal: 1) ].each do |path|
      get path
      assert_select chat, 0, path
    end
    get leads_path
    assert_select "a[href='#{lead_path(@lead)}']", 0
    get conversations_path(test: 1)
    assert_select chat, 1

    sign_in_account(admin_user)
    get admin_instagram_conversation_path(@conversation)
    assert_select "span.ui-badge", "Test"
  end

  test "a chat shows its newest message at the bottom" do
    create_dm!(@conversation, "customer", "The first message", at: 2.hours.ago)
    create_dm!(@conversation, "human", "The newest message", at: 1.hour.ago)

    get conversation_path(@conversation)

    assert_operator response.body.index("The first message"), :<, response.body.index("The newest message")
  end

  test "home counts the chats waiting on the team and warns when replies are drafts" do
    create_dm!(@conversation, "customer", "Can someone call me?")
    @conversation.activate_handoff!
    DmSetting.current.update!(send_replies: false)

    get root_path
    assert_response :success
    assert_includes response.body, "Needs a reply"
    assert_includes response.body, "Can someone call me?"
    assert_includes response.body, "saving its replies as drafts"
  end

  test "an item can be marked ordered and corrected" do
    patch mark_ordered_lead_item_path(@lead, @item)
    assert_equal "ordered", @item.reload.status

    patch lead_item_path(@lead, @item), params: { customer_item: { variant: "grey", price: "40" } }
    assert_equal [ "grey", BigDecimal("40") ], [ @item.reload.variant, @item.price ]
    assert_equal %w[bot team team], %i[name variant price].map { |field| @item.detail_source(field) }

    [ lead_path(@lead), leads_path, admin_lead_path(@lead) ].each do |path|
      sign_in_account if path.start_with?("/admin")
      get path
      assert_select ".ui-source", { text: "Team", minimum: 2 }, path
    end
  end

  test "the team can take a chat over, hand it back and end the visit" do
    patch take_over_conversation_path(@conversation)
    assert @conversation.reload.handoff_active?

    patch hand_back_conversation_path(@conversation)
    assert_not @conversation.reload.handoff_active?

    post end_visit_conversation_path(@conversation)
    assert_nil @conversation.reload.open_lead
  end

  test "FAQs are added, edited and deleted without JSON" do
    connected_account

    post knowledge_entries_path(kind: "faqs"), params: { entry: { title: "Delivery", keywords: "delivery, kab tak", answer: "2 to 4 weeks." } }
    assert_redirected_to knowledge_path
    faqs = InstagramAccount.singleton.business_content.reload.faq_entries
    assert_equal({ "title" => "Delivery", "keywords" => [ "delivery", "kab tak" ], "answer" => "2 to 4 weeks." }, faqs.last)

    index = faqs.size - 1
    patch knowledge_entry_path(kind: "faqs", id: index), params: { entry: { title: "Delivery", keywords: "", answer: "3 weeks." } }
    assert_equal "3 weeks.", InstagramAccount.singleton.business_content.reload.faq_entries[index]["answer"]

    post knowledge_entries_path(kind: "faqs"), params: { entry: { title: "", answer: "" } }
    assert_response :unprocessable_entity

    delete knowledge_entry_path(kind: "faqs", id: index)
    assert_equal index, InstagramAccount.singleton.business_content.reload.faq_entries.size
  end

  test "the business edits its own buttons" do
    post quick_replies_path, params: { dm_quick_reply: { moment: DmQuickReply::MOMENTS.first, action: "ask_ai", position: 9, active: "1",
      titles: { "english" => "Sizes?" } } }
    assert_redirected_to quick_replies_path
    assert DmQuickReply.exists?(position: 9)
  end

  test "customer details live on the chat, and the old customer pages send people there" do
    get customers_path
    assert_redirected_to conversations_path
    get customer_path(@contact)
    assert_redirected_to conversation_path(@conversation)

    patch customer_path(@contact), params: { instagram_contact: { phone_number: "03000000000", address: "House 1, Street 2" } }
    assert_redirected_to conversation_path(@conversation)
    assert_equal [ "03000000000", "House 1, Street 2" ], @contact.reload.values_at(:phone_number, :address)

    get conversation_path(@conversation)
    assert_includes response.body, "03000000000"
    assert_select "dd .ui-source", text: "Team", count: 2
    assert_select "dd .ui-source", text: "Bot", count: 1
    assert_includes response.body, "Wool Scarf"

    get conversations_path
    assert_select ".ui-source", text: "Team"
  end

  test "leads list what to order, ready first, and items are marked ordered from it" do
    other = InstagramConversation.create!(instagram_contact: InstagramContact.create!(ig_scoped_user_id: "browsing-user", username: "just_looking"))
    other.open_lead!

    get leads_path
    assert_response :success
    assert_operator response.body.index("Wool Scarf"), :<, response.body.index("just_looking")
    assert_select "form[action=?]", mark_ordered_lead_item_path(@lead, @item)

    patch mark_ordered_lead_item_path(@lead, @item), headers: { "HTTP_REFERER" => leads_url }
    assert_redirected_to leads_url
    assert_equal "ordered", @item.reload.status

    @lead.close!
    get leads_path(state: "closed")
    assert_includes response.body, "Wool Scarf"
    get leads_path
    assert_not_includes response.body, "Wool Scarf"
  end
end
