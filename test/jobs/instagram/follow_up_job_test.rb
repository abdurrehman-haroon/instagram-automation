require "test_helper"

module Instagram
  class FollowUpJobTest < ActiveJob::TestCase
    setup do
      connected_account
      @conversation = create_conversation!
      @conversation.instagram_contact.update!(language: "roman_urdu")
      @conversation.instagram_contact.update!(phone_number: "+923000000000")
      create_dm!(@conversation, :customer, "mujhe yeh chahiye", at: 3.hours.ago)
      @reply = create_dm!(@conversation, :assistant, "Apna shehar bata dein?", at: 3.hours.ago)
    end

    test "sends one fixed message in the customer's language, asking only for what is missing" do
      travel_to_daytime do
        with_env("INSTAGRAM_SEND_REPLIES" => "false") do
          FollowUpJob.perform_now(@conversation.id, @reply.id)
          FollowUpJob.perform_now(@conversation.id, @conversation.instagram_messages.maximum(:id))
        end
      end

      sent = @conversation.instagram_messages.outbound_scope.order(:id).last
      assert_equal FollowUpJob::MESSAGES.dig("roman_urdu", "city"), sent.content
      assert_equal "follow_up", sent.message_type
      assert @conversation.reload.follow_up_sent_at
      assert_equal 3, @conversation.instagram_messages.count
    end

    test "does nothing when the customer has written since" do
      create_dm!(@conversation, :customer, "ok")

      travel_to_daytime { FollowUpJob.perform_now(@conversation.id, @reply.id) }

      assert_nil @conversation.reload.follow_up_sent_at
    end

    test "does nothing after a refusal or during a handoff" do
      @conversation.update!(refused: [ "city" ])
      travel_to_daytime { FollowUpJob.perform_now(@conversation.id, @reply.id) }
      assert_nil @conversation.reload.follow_up_sent_at

      @conversation.update!(refused: [], handoff_active: true)
      travel_to_daytime { FollowUpJob.perform_now(@conversation.id, @reply.id) }
      assert_nil @conversation.reload.follow_up_sent_at
    end

    test "does nothing in a personal chat" do
      @conversation.instagram_contact.mark_personal!

      travel_to_daytime { FollowUpJob.perform_now(@conversation.id, @reply.id) }

      assert_nil @conversation.reload.follow_up_sent_at
    end

    test "waits until the quiet hours end" do
      travel_to Time.find_zone("Asia/Karachi").local(2026, 12, 15, 23, 0) do
        @conversation.instagram_messages.update_all(received_at: 1.hour.ago, sent_at: 1.hour.ago)

        FollowUpJob.perform_now(@conversation.id, @reply.id)

        assert_enqueued_with(job: FollowUpJob, at: Time.find_zone("Asia/Karachi").local(2026, 12, 16, 10, 0))
        assert_nil @conversation.reload.follow_up_sent_at
      end
    end

    test "skips it when the quiet hours would end after Meta's window" do
      travel_to Time.find_zone("Asia/Karachi").local(2026, 12, 15, 23, 0) do
        @conversation.instagram_messages.update_all(received_at: 20.hours.ago, sent_at: 20.hours.ago)

        FollowUpJob.perform_now(@conversation.id, @reply.id)

        assert_no_enqueued_jobs(only: FollowUpJob)
      end
    end

    private

    def travel_to_daytime(&block)
      travel_to(Time.find_zone("Asia/Karachi").local(2026, 12, 15, 14, 0)) do
        @conversation.instagram_messages.update_all(received_at: 3.hours.ago, sent_at: 3.hours.ago)
        block.call
      end
    end
  end
end
