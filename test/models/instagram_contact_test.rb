require "test_helper"

class InstagramContactTest < ActiveSupport::TestCase
  test "timeline events combine messages and comments chronologically" do
    contact = InstagramContact.create!(ig_scoped_user_id: "timeline-user")
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: 2.hours.ago)
    message = InstagramMessage.create!(
      instagram_contact: contact,
      instagram_conversation: conversation,
      direction: "inbound",
      role: "customer",
      platform_message_id: "timeline-mid",
      content: "hello",
      status: InstagramMessage.status_by_slug!("message_received"),
      received_at: 2.hours.ago
    )
    comment = InstagramComment.create!(
      instagram_contact: contact,
      comment_id: "timeline-comment",
      role: "customer",
      status: InstagramComment.status_by_slug!("comment_reply_skipped"),
      created_at: 1.hour.ago
    )

    events = contact.timeline_events

    assert_equal [ "message", "comment" ], events.map { |event| event.fetch(:type) }
    assert_equal [ message, comment ], events.map { |event| event.fetch(:record) }
  end
end
