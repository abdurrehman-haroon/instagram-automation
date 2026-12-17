require "test_helper"

class LeadsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
    @contact = InstagramContact.create!(ig_scoped_user_id: "lead-contact", username: "lead_user", phone_number: "03000000000", city: "Lahore")
    @conversation = InstagramConversation.create!(instagram_contact: @contact, last_message_at: Time.current)
  end

  test "index lists leads with their wanted items and filters by stage" do
    lead = @conversation.open_lead!
    lead.update!(stage: "interested")
    add_item(lead, name: "Leather Tote", status: "wants")

    get admin_leads_path
    assert_response :success
    assert_includes response.body, "@lead_user".delete("@")
    assert_includes response.body, "Leather Tote"
    assert_select "a[href=?]", admin_lead_path(lead)

    get admin_leads_path(stage: "ready")
    assert_not_includes response.body, "Leather Tote"
  end

  test "an item can be marked ordered from the leads list" do
    lead = @conversation.open_lead!
    item = add_item(lead, name: "Leather Tote", status: "wants")

    get admin_leads_path
    assert_select "form[action=?]", mark_ordered_admin_lead_customer_item_path(lead, item)

    patch mark_ordered_admin_lead_customer_item_path(lead, item), headers: { "HTTP_REFERER" => admin_leads_url }
    assert_redirected_to admin_leads_url
    assert_equal "ordered", item.reload.status
  end

  test "a lead can be created, shown, edited, closed, reopened and deleted" do
    post admin_leads_path, params: { lead: { instagram_conversation_id: @conversation.id, stage: "browsing" } }
    lead = Lead.last
    assert_redirected_to admin_lead_path(lead)

    post admin_leads_path, params: { lead: { instagram_conversation_id: @conversation.id, stage: "browsing" } }
    assert_response :unprocessable_entity, "one open lead per chat"

    get admin_lead_path(lead)
    assert_response :success
    assert_includes response.body, "Lahore"

    patch admin_lead_path(lead), params: { lead: { stage: "contactable", closed: "0" } }
    assert_equal "contactable", lead.reload.stage

    post close_admin_lead_path(lead)
    assert_not lead.reload.open?
    post reopen_admin_lead_path(lead)
    assert lead.reload.open?

    item = add_item(lead, name: "Bag")
    delete admin_lead_path(lead)
    assert_redirected_to admin_leads_path
    assert_nil item.reload.lead_id, "the item stays on the customer"
  end

  test "items can be added, edited and deleted on a lead" do
    lead = @conversation.open_lead!

    get new_admin_lead_customer_item_path(lead)
    assert_response :success
    post admin_lead_customer_items_path(lead), params: { customer_item: { number: 1, name: "Wool Scarf", source: "link", order_type: "custom",
      status: "wants", url: "https://www.example.co.uk/scarf", price: "35", currency: "GBP" } }
    item = lead.customer_items.sole
    assert_equal [ BigDecimal("35"), BigDecimal("5.83"), @contact ], [ item.price, item.vat, item.instagram_contact ]

    get edit_admin_lead_customer_item_path(lead, item)
    assert_response :success
    patch admin_lead_customer_item_path(lead, item), params: { customer_item: { variant: "grey", status: "declined" } }
    assert_equal [ "grey", "declined" ], item.reload.values_at(:variant, :status)

    patch admin_lead_customer_item_path(lead, item), params: { customer_item: { source: "nonsense" } }
    assert_response :unprocessable_entity

    delete admin_lead_customer_item_path(lead, item)
    assert_not CustomerItem.exists?(item.id)
  end

  private

  def add_item(lead, name:, status: "asked")
    lead.customer_items.create!(instagram_contact: @contact, instagram_conversation: @conversation, number: lead.next_item_number,
      source: "description", name: name, status: status)
  end
end
