require "test_helper"

module Instagram
  class ProcessIncomingMessageJobTest < ActiveJob::TestCase
    test "human keyword sends handoff acknowledgement and skips ai turn" do
      account = connected_account
      webhook = incoming_message_webhook(text: "admin se baat karni hai")
      sent_replies = []
      fake_sender = Object.new
      fake_sender.define_singleton_method(:call) do |reply_text:, metadata: {}, quick_replies: nil, reply_to_platform_message_id: nil|
        sent_replies << {
          reply_text: reply_text,
          metadata: metadata,
          reply_to_platform_message_id: reply_to_platform_message_id
        }
      end
      fake_turn = Object.new
      fake_turn.define_singleton_method(:call) { raise "AI turn should not run" }

      Dms::Sender.stub(:new, ->(**) { fake_sender }) do
        Dms::ProcessAiTurn.stub(:new, ->(**) { fake_turn }) do
          ProcessIncomingMessageJob.perform_now(webhook.id)
        end
      end

      conversation = InstagramContact.find_by!(ig_scoped_user_id: "customer-1").instagram_conversations.first
      assert conversation.handoff_active?
      assert_equal 1, sent_replies.length
      assert_equal Dms::ProcessInbound::HUMAN_HANDOFF_ACKNOWLEDGEMENT, sent_replies.first.fetch(:reply_text)
      assert_equal true, sent_replies.first.fetch(:metadata).fetch("handoff_acknowledgement")
      assert_equal 1, ActionMailer::Base.deliveries.length
    end

    test "normal message runs ai turn" do
      connected_account
      webhook = incoming_message_webhook(text: "what is price?")
      called = false
      fake_result = Struct.new(:status) do
        def reenqueue?
          false
        end
      end.new(:processed)
      fake_turn = Object.new
      fake_turn.define_singleton_method(:call) do
        called = true
        fake_result
      end

      Dms::ProcessAiTurn.stub(:new, ->(**) { fake_turn }) do
        ProcessIncomingMessageJob.perform_now(webhook.id)
      end

      assert called
      message = InstagramMessage.find_by(platform_message_id: webhook.message_payload.fetch("mid"), role: "customer")
      assert message
      assert_enqueued_with(job: SyncContactProfileJob, args: [ message.instagram_contact_id ])
    end

    test "message from existing commenter reuses contact" do
      connected_account
      contact = InstagramContact.create!(ig_scoped_user_id: "shared-user-2", username: "comment_user")
      webhook = incoming_message_webhook(text: "what is price?", sender_id: "shared-user-2")
      fake_result = Struct.new(:status) do
        def reenqueue?
          false
        end
      end.new(:processed)
      fake_turn = Object.new
      fake_turn.define_singleton_method(:call) { fake_result }

      Dms::ProcessAiTurn.stub(:new, ->(**) { fake_turn }) do
        ProcessIncomingMessageJob.perform_now(webhook.id)
      end

      message = InstagramMessage.find_by!(platform_message_id: webhook.message_payload.fetch("mid"), role: "customer")
      assert_equal contact.id, message.instagram_contact_id
      assert_enqueued_with(job: SyncContactProfileJob, args: [ contact.id ])
    end

    test "message from existing named contact does not enqueue profile sync" do
      connected_account
      contact = InstagramContact.create!(ig_scoped_user_id: "named-message-user", username: "named_message_user", name: "Named Message User")
      webhook = incoming_message_webhook(text: "what is price?", sender_id: "named-message-user")
      fake_result = Struct.new(:status) do
        def reenqueue?
          false
        end
      end.new(:processed)
      fake_turn = Object.new
      fake_turn.define_singleton_method(:call) { fake_result }

      assert_no_enqueued_jobs only: SyncContactProfileJob do
        Dms::ProcessAiTurn.stub(:new, ->(**) { fake_turn }) do
          ProcessIncomingMessageJob.perform_now(webhook.id)
        end
      end

      message = InstagramMessage.find_by!(platform_message_id: webhook.message_payload.fetch("mid"), role: "customer")
      assert_equal contact.id, message.instagram_contact_id
    end

    test "echo message records a human outbound message and skips ai turn" do
      connected_account
      webhook = incoming_message_webhook(text: "manual reply", echo: true)
      fake_turn = Object.new
      fake_turn.define_singleton_method(:call) { raise "AI turn should not run" }

      Dms::ProcessAiTurn.stub(:new, ->(**) { fake_turn }) do
        ProcessIncomingMessageJob.perform_now(webhook.id)
      end

      message = InstagramMessage.find_by!(platform_message_id: webhook.message_payload.fetch("mid"))
      assert_equal "outbound", message.direction
      assert_equal "human", message.role
      assert_equal "message_sent", message.status.slug
    end

    private

    def incoming_message_webhook(text:, echo: false, sender_id: "customer-1")
      mid = "mid-#{SecureRandom.hex(4)}"
      IncomingWebhook.create!(
        source: "meta_instagram",
        object_type: "instagram",
        event_type: "message",
        entry_id: "entry-1",
        sender_id: sender_id,
        recipient_id: "business-1",
        message_id: mid,
        signature_valid: true,
        received_at: Time.current,
        payload: {
          "entry" => { "id" => "entry-1" },
          "event" => {
            "sender" => { "id" => sender_id },
            "recipient" => { "id" => "business-1" },
            "timestamp" => (Time.current.to_f * 1000).to_i,
            "message" => { "mid" => mid, "text" => text, "is_echo" => echo }
          }
        }
      )
    end
  end
end
