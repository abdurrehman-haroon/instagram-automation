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

      Messaging::Delivery::SendReply.stub(:new, fake_sender) do
        Workflow::ProcessTurn.stub(:new, fake_turn) do
          ProcessIncomingMessageJob.perform_now(webhook.id)
        end
      end

      conversation = InstagramContact.find_by!(ig_scoped_user_id: "customer-1").instagram_conversations.first
      assert conversation.handoff_active?
      assert_equal 1, sent_replies.length
      assert_equal ProcessIncomingMessageJob::HUMAN_HANDOFF_ACKNOWLEDGEMENT, sent_replies.first.fetch(:reply_text)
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

      Workflow::ProcessTurn.stub(:new, fake_turn) do
        ProcessIncomingMessageJob.perform_now(webhook.id)
      end

      assert called
    end

    private

    def incoming_message_webhook(text:)
      IncomingWebhook.create!(
        source: "meta_instagram",
        object_type: "instagram",
        event_type: "message",
        entry_id: "entry-1",
        sender_id: "customer-1",
        recipient_id: "business-1",
        message_id: "mid-#{SecureRandom.hex(4)}",
        signature_valid: true,
        received_at: Time.current,
        payload: {
          "entry" => { "id" => "entry-1" },
          "event" => {
            "sender" => { "id" => "customer-1" },
            "recipient" => { "id" => "business-1" },
            "timestamp" => (Time.current.to_f * 1000).to_i,
            "message" => { "mid" => "mid-#{SecureRandom.hex(4)}", "text" => text }
          }
        }
      )
    end
  end
end
