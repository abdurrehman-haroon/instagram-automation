require "test_helper"

module Dms
  class ProcessAiTurnTest < ActiveSupport::TestCase
    test "appends disclaimer to the first AI reply only" do
      conversation = create_conversation!
      inbound = create_message!(
        conversation: conversation,
        direction: "inbound",
        role: "customer",
        content: "price?"
      )
      turn = ProcessAiTurn.new(inbound_message: inbound, account: connected_account)

      first_reply = turn.send(:append_first_ai_message_disclaimer, "Please share the exact item reference.")

      assert_includes first_reply, "Please share the exact item reference."
      assert_includes first_reply, ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER

      create_message!(
        conversation: conversation,
        direction: "outbound",
        role: "assistant",
        content: first_reply
      )

      second_reply = turn.send(:append_first_ai_message_disclaimer, "Thanks.")

      assert_equal "Thanks.", second_reply
    end

    private

    def create_conversation!
      contact = InstagramContact.create!(ig_scoped_user_id: "dm-turn-user")
      status = InstagramConversation.status_by_slug!("active")
      InstagramConversation.create!(
        instagram_contact: contact,
        status: status,
        disposition: status.dispositions.active.find_by(slug: "general")
      )
    end

    def create_message!(conversation:, direction:, role:, content:)
      InstagramMessage.create!(
        instagram_contact: conversation.instagram_contact,
        instagram_conversation: conversation,
        direction: direction,
        role: role,
        platform_message_id: "mid-#{SecureRandom.hex(4)}",
        content: content,
        status: InstagramMessage.status_by_slug!(direction == "inbound" ? "message_received" : "message_sent"),
        received_at: direction == "inbound" ? Time.current : nil,
        sent_at: direction == "outbound" ? Time.current : nil,
        payload: {}
      )
    end
  end
end
