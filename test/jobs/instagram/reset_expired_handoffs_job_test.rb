require "test_helper"

module Instagram
  class ResetExpiredHandoffsJobTest < ActiveJob::TestCase
    include ActionMailer::TestHelper

    setup { connected_account }

    test "messages missed during a pause are answered and the team is told" do
      conversation = paused_conversation(conversation_state: { "product_reference_type" => "external_link", "product_reference_value" => "https://shop.co.uk/a" })
      create_dm!(conversation, :human, "we can do that", at: 6.hours.ago)
      webhook = create_webhook!({ "message" => { "mid" => "m1" } }, id: "m1")
      missed = create_dm!(conversation, :customer, "what about delivery?", at: 5.hours.ago, webhook: webhook)

      assert_enqueued_with(job: ProcessIncomingMessageJob, args: [ webhook.id ]) { ResetExpiredHandoffsJob.perform_now }

      conversation.reload
      assert_not conversation.handoff_active?
      assert_equal "https://shop.co.uk/a", conversation.conversation_state["product_reference_value"]
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: conversation).call
      assert_equal [ missed.id ], batch.message_ids
      assert_enqueued_email_with TeamAlertMailer, :customer_waiting, params: { conversation: conversation, recipient: "owner@example.com" }
    end

    test "nothing is sent when the team already replied or the customer just said thanks" do
      answered = paused_conversation
      create_dm!(answered, :customer, "delivery?", at: 6.hours.ago)
      create_dm!(answered, :human, "two weeks", at: 5.hours.ago)
      closed = paused_conversation
      create_dm!(closed, :human, "two weeks", at: 6.hours.ago)
      create_dm!(closed, :customer, "ok thanks!", at: 5.hours.ago)

      assert_no_enqueued_jobs { ResetExpiredHandoffsJob.perform_now }
      assert_not answered.reload.handoff_active?
      assert_not closed.reload.handoff_active?
    end

    test "a nudge still counts as waiting" do
      conversation = create_conversation!
      create_dm!(conversation, :customer, "👍")
      assert_empty conversation.unanswered_customer_messages

      create_dm!(conversation, :customer, "??")
      assert_equal 2, conversation.unanswered_customer_messages.size
    end

    test "messages past Meta's reply window are not answered by the bot" do
      conversation = paused_conversation
      create_dm!(conversation, :customer, "delivery?", at: 25.hours.ago)

      assert_no_enqueued_jobs(only: ProcessIncomingMessageJob) { ResetExpiredHandoffsJob.perform_now }
      assert_not conversation.reload.handoff_active?
    end

    test "team is reminded when a customer who asked for a person got nobody" do
      conversation = create_conversation!
      conversation.activate_handoff!(reason: "user_requested_human")
      conversation.update!(handoff_at: 5.hours.ago)

      assert_enqueued_jobs(1, only: ActionMailer::MailDeliveryJob) { ResetExpiredHandoffsJob.perform_now }

      old = create_conversation!
      old.activate_handoff!(reason: "user_requested_human")
      old.update!(handoff_at: 5.days.ago)
      assert_no_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { ResetExpiredHandoffsJob.perform_now }
      assert_not old.reload.handoff_active?
    end

    test "the first message after a pause ends is not skipped" do
      conversation = paused_conversation
      create_dm!(conversation, :human, "done", at: 5.hours.ago)
      message = create_dm!(conversation, :customer, "I have another question")

      result = Workflow::Turns::Preflight.new(conversation: conversation, business_content: InstagramAccountBusinessContent.new).call

      assert_equal :continue, result.status
      assert_equal [ message.id ], result.batch.message_ids
    end

    test "resolving a handoff does not make the bot answer old messages" do
      conversation = paused_conversation
      message = create_dm!(conversation, :customer, "delivery?")

      conversation.resolve_handoff!

      assert_equal message.id, conversation.last_ai_processed_message_id
    end

    private

    def paused_conversation(**attributes)
      create_conversation!(handoff_active: true, handoff_at: 6.hours.ago, last_human_message_at: 5.hours.ago, **attributes)
    end
  end
end
