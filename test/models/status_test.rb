require "test_helper"

class StatusTest < ActiveSupport::TestCase
  test "for_model returns statuses for the requested model" do
    conversation_status = Status.create!(
      statusable_type: "InstagramConversation",
      slug: "active",
      name: "Active",
      position: 10,
      requires_disposition: true
    )
    Status.create!(
      statusable_type: "InstagramMessage",
      slug: "message_received",
      name: "Message Received",
      position: 110,
      requires_disposition: false
    )

    assert_equal [conversation_status], Status.for_model("InstagramConversation").to_a
  end

  test "slug is unique within a model catalog" do
    Status.create!(
      statusable_type: "InstagramConversation",
      slug: "active",
      name: "Active",
      position: 10,
      requires_disposition: true
    )

    duplicate = Status.new(
      statusable_type: "InstagramConversation",
      slug: "active",
      name: "Still Active",
      position: 20,
      requires_disposition: false
    )

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:slug], "has already been taken"
  end
end
