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
          perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { ProcessIncomingMessageJob.perform_now(webhook.id) }
        end
      end

      conversation = InstagramContact.find_by!(ig_scoped_user_id: "customer-1").instagram_conversations.first
      assert conversation.handoff_active?
      assert_equal 1, sent_replies.length
      assert_equal Dms::ProcessInbound::HUMAN_HANDOFF_ACKNOWLEDGEMENT, sent_replies.first.fetch(:reply_text)
      assert_equal true, sent_replies.first.fetch(:metadata).fetch("handoff_acknowledgement")
      assert_equal 1, ActionMailer::Base.deliveries.length
    end

    test "a rate limit waits as long as the AI provider asks, without recording a failed reply" do
      connected_account
      webhook = incoming_message_webhook(text: "what is price?")
      limit = Faraday::TooManyRequestsError.new("slow down", { status: 429, headers: { "retry-after" => "45" } })
      turn = Object.new
      turn.define_singleton_method(:call) { raise limit }

      freeze_time do
        Dms::ProcessAiTurn.stub(:new, ->(**) { turn }) { ProcessIncomingMessageJob.perform_now(webhook.id) }

        assert_enqueued_with(job: ProcessIncomingMessageJob, at: 45.seconds.from_now)
      end
      assert_empty InstagramMessage.where(direction: "outbound")
      assert_empty ActionMailer::Base.deliveries
    end

    test "a rate limit of hours goes to the team instead of keeping the customer waiting" do
      connected_account
      webhook = incoming_message_webhook(text: "what is price?")
      limit = Faraday::TooManyRequestsError.new("daily limit", { status: 429, headers: { "retry-after" => "7200" } })
      turn = Object.new
      turn.define_singleton_method(:call) { raise limit }
      alerted = []

      Alerts::Team.stub(:new, -> { Struct.new(:calls) { def processing_failed(**args) = calls << args }.new(alerted) }) do
        Dms::ProcessAiTurn.stub(:new, ->(**) { turn }) { ProcessIncomingMessageJob.perform_now(webhook.id) }
      end

      assert_equal 1, alerted.size
      assert_no_enqueued_jobs(only: ProcessIncomingMessageJob)
    end

    test "normal message runs ai turn" do
      connected_account
      webhook = incoming_message_webhook(text: "what is price?")
      called = false
      fake_result = Dms::ProcessAiTurn::Result.new(status: :processed)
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

    test "a message for a conversation another worker is answering is looked at again when its claim runs out" do
      connected_account
      webhook = incoming_message_webhook(text: "and in black?")
      claimed_until = 2.minutes.from_now.change(usec: 0)
      fake_turn = Object.new
      fake_turn.define_singleton_method(:call) do
        InstagramConversation.last.update!(ai_turn_claimed_until: claimed_until)
        Dms::ProcessAiTurn::Result.new(status: :busy)
      end

      Dms::ProcessAiTurn.stub(:new, ->(**) { fake_turn }) do
        ProcessIncomingMessageJob.perform_now(webhook.id)
      end

      assert_enqueued_with(job: ProcessIncomingMessageJob, args: [ webhook.id ], at: claimed_until + 1.second)
    end

    test "typing is shown in the customer's chat, once, without holding up the reply" do
      connected_account
      webhook = incoming_message_webhook(text: "is it in stock?")
      composer = Object.new
      composer.define_singleton_method(:call) { { "reply_text" => "Yes, it is.", "facts" => {}, "llm_metadata" => {} } }

      Ai::ReplyComposer.stub(:new, ->(**) { composer }) { ProcessIncomingMessageJob.perform_now(webhook.id) }
      conversation = InstagramMessage.find_by!(platform_message_id: webhook.message_payload.fetch("mid")).instagram_conversation
      assert_enqueued_jobs 1, only: ShowTypingJob

      bodies = []
      graph = Object.new
      graph.define_singleton_method(:post_json) { |_path, body:, **| bodies << body }
      MetaGraph::Client.stub(:new, ->(**) { graph }) { ShowTypingJob.perform_now(conversation.id) }

      assert_equal [ { recipient: { id: conversation.instagram_contact.ig_scoped_user_id }, sender_action: "typing_on" } ], bodies
    end

    test "message from existing commenter reuses contact" do
      connected_account
      contact = InstagramContact.create!(ig_scoped_user_id: "shared-user-2", username: "comment_user")
      webhook = incoming_message_webhook(text: "what is price?", sender_id: "shared-user-2")
      fake_result = Dms::ProcessAiTurn::Result.new(status: :processed)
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
      fake_result = Dms::ProcessAiTurn::Result.new(status: :processed)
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

    test "human reply pauses the bot until the cool off period ends" do
      connected_account
      ProcessIncomingMessageJob.perform_now(echo_webhook(recipient_id: "customer-1").id)

      conversation = InstagramContact.find_by!(ig_scoped_user_id: "customer-1").instagram_conversations.first
      assert conversation.handoff_active?
      assert_empty ActionMailer::Base.deliveries

      Ai::ReplyComposer.stub(:new, ->(**) { raise "AI should be paused" }) do
        ProcessIncomingMessageJob.perform_now(incoming_message_webhook(text: "what is price?").id)
      end

      travel 3.hours
      ResetExpiredHandoffsJob.perform_now
      assert conversation.reload.handoff_active?

      travel 2.hours
      ResetExpiredHandoffsJob.perform_now
      assert_not conversation.reload.handoff_active?
    end

    test "echo of a bot reply saved while waiting for the lock does not pause the bot" do
      connected_account
      webhook = echo_webhook(recipient_id: "customer-1")
      contact = InstagramContact.create!(ig_scoped_user_id: "customer-1")
      conversation = InstagramConversation.create!(instagram_contact: contact)
      save_bot_reply = lambda do
        InstagramMessage.create!(
          instagram_contact: contact, instagram_conversation: conversation, direction: "outbound", role: "assistant",
          platform_message_id: webhook.message_id, content: "bot reply", payload: {},
          status: InstagramMessage.status_by_slug!("message_sent")
        )
      end
      original = InstagramConversation.instance_method(:with_lock)
      InstagramConversation.define_method(:with_lock) { |*args, &block| save_bot_reply.call; original.bind_call(self, *args, &block) }

      begin
        ProcessIncomingMessageJob.perform_now(webhook.id)
      ensure
        InstagramConversation.remove_method(:with_lock)
      end

      assert_equal "assistant", InstagramMessage.find_by!(platform_message_id: webhook.message_id).role
      assert_not conversation.reload.handoff_active?
    end

    test "an old human reply does not expire a new handoff" do
      contact = InstagramContact.create!(ig_scoped_user_id: "customer-1")
      conversation = InstagramConversation.create!(
        instagram_contact: contact, handoff_at: 3.days.ago, last_human_message_at: 2.days.ago
      )
      conversation.activate_handoff!(reason: "user_requested_human")
      connected_account

      ResetExpiredHandoffsJob.perform_now

      assert conversation.reload.handoff_active?
    end

    private

    # Echoes are sent by the business, so the customer is the recipient.
    def echo_webhook(recipient_id:)
      incoming_message_webhook(text: "manual reply", echo: true, sender_id: "business-1", recipient_id: recipient_id)
    end

    def incoming_message_webhook(text:, echo: false, sender_id: "customer-1", recipient_id: "business-1")
      mid = "mid-#{SecureRandom.hex(4)}"
      IncomingWebhook.create!(
        source: "meta_instagram",
        object_type: "instagram",
        event_type: "message",
        entry_id: "entry-1",
        sender_id: sender_id,
        recipient_id: recipient_id,
        message_id: mid,
        signature_valid: true,
        received_at: Time.current,
        payload: {
          "entry" => { "id" => "entry-1" },
          "event" => {
            "sender" => { "id" => sender_id },
            "recipient" => { "id" => recipient_id },
            "timestamp" => (Time.current.to_f * 1000).to_i,
            "message" => { "mid" => mid, "text" => text, "is_echo" => echo }
          }
        }
      )
    end
  end
end
