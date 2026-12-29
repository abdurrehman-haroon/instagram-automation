require "test_helper"

module Instagram
  class ResetExpiredHandoffsJobTest < ActiveJob::TestCase
    include ActionMailer::TestHelper

    setup { connected_account }

    test "messages sent during a pause are never answered, and nobody is emailed" do
      conversation = paused_conversation(ask_counts: { "phone" => 1 })
      create_dm!(conversation, :human, "we can do that", at: 6.hours.ago)
      webhook = create_webhook!({ "message" => { "mid" => "m1" } }, id: "m1")
      create_dm!(conversation, :customer, "what about delivery?", at: 5.hours.ago, webhook: webhook)

      assert_no_enqueued_jobs { ResetExpiredHandoffsJob.perform_now }

      conversation.reload
      assert_not conversation.handoff_active?
      assert_equal({ "phone" => 1 }, conversation.ask_counts, "an unanswered message keeps the chat's state")
      assert_empty Messaging::Batching::InboundBatchBuilder.new(conversation: conversation).call.messages
    end

    test "only the message written after the pause ended is answered" do
      conversation = paused_conversation
      create_dm!(conversation, :customer, "what about delivery?", at: 4.hours.ago)
      new_message = create_dm!(conversation, :customer, "and do you have this in red?", at: 1.minute.ago)

      result = Workflow::Turns::Preflight.new(conversation: conversation, business_content: InstagramAccountBusinessContent.new).call

      assert_equal [ new_message.id ], result.batch.message_ids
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
