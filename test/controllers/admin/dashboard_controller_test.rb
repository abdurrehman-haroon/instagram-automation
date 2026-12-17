require "test_helper"

class Admin::DashboardControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
    @conversation = create_conversation!(last_message_at: Time.current)
    @conversation.instagram_contact.update!(username: "dash_buyer", phone_number: "03000000000", city: "Lahore")
  end

  test "shows health, today's counts, what needs a person and the latest chats" do
    create_dm!(@conversation, "customer", "Is the tote in stock?")
    create_dm!(@conversation, "assistant", "Yes, it is.", status: "message_failed")
    lead = @conversation.open_lead!
    lead.update!(stage: "ready", ready_at: Time.current)
    @conversation.activate_handoff!

    get admin_root_path
    assert_response :success
    assert_select "a[href=?]", edit_admin_config_dm_settings_path
    assert_select "a[href=?]", admin_lead_path(lead)
    assert_select "a[href=?]", admin_instagram_conversation_path(@conversation)
    assert_includes response.body, "Bot: Yes, it is."
    assert_includes response.body, "Team has it"
    assert_includes response.body, "Failed replies, 24 h"
    assert_not_includes response.body, "Disposition"
  end

  test "opens with no chats at all" do
    @conversation.destroy!

    get admin_root_path
    assert_response :success
    assert_includes response.body, "No chats yet"
  end
end
