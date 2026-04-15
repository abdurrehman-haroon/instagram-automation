require "test_helper"

class InstagramConversationTest < ActiveSupport::TestCase
  test "handoff cooldown remains active until the cool off window expires" do
    account = create_connected_account!
    account.create_business_content!(profile: { "cool_off_period_hours" => 4 }, faq_entries: [], policy_entries: []) unless account.business_content
    _contact, conversation = create_contact_and_conversation!
    conversation.update!(handoff_active: true, handoff_at: 2.hours.ago, last_human_message_at: 1.hour.ago)

    assert_equal true, conversation.handoff_cooldown_active?(business_content: account.business_content)
  end
end
