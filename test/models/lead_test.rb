require "test_helper"

class LeadTest < ActiveSupport::TestCase
  test "a chat has one open lead, and a new one after it is closed" do
    conversation = create_conversation!
    first = conversation.open_lead!

    assert_equal first, conversation.open_lead!
    first.close!
    second = conversation.open_lead!

    assert_not_equal first, second
    assert_equal conversation.instagram_contact, second.instagram_contact
  end

  test "the stage only goes up, and ready records when" do
    lead = create_conversation!.open_lead!

    lead.raise_stage!("contactable")
    lead.raise_stage!("interested")
    assert_equal "contactable", lead.reload.stage
    assert_nil lead.ready_at

    lead.raise_stage!("ready")
    assert_equal "ready", lead.reload.stage
    assert_not_nil lead.ready_at
  end
end
