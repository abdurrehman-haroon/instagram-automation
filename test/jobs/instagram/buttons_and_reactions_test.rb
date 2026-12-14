require "test_helper"

module Instagram
  class ButtonsAndReactionsTest < ActiveJob::TestCase
    setup do
      connected_account
      @conversation = create_conversation!(ig_id: "customer-1")
    end

    test "a tapped button is answered like a typed message" do
      webhook = create_webhook!({
        "sender" => { "id" => "customer-1" }, "timestamp" => (Time.current.to_f * 1000).to_i,
        "postback" => { "mid" => "tap-1", "title" => "Delivery info", "payload" => "CITY:Lahore" }
      }, type: "postback", id: "tap-1")
      turns = []
      turn = Object.new
      turn.define_singleton_method(:call) { Dms::ProcessAiTurn::Result.new(status: :processed) }

      Dms::ProcessAiTurn.stub(:new, ->(inbound_message:, **) { turns << inbound_message; turn }) do
        ProcessIncomingMessageJob.perform_now(webhook.id)
      end

      assert_equal [ "Delivery info" ], turns.map(&:content)
      details = Workflow::Contacts::DetailExtractor.new(
        inbound_batch: Messaging::Batching::InboundBatchBuilder.new(conversation: @conversation).call
      ).call
      assert_equal "Lahore", details["city_value"]
    end

    test "reactions are kept on the message and can be taken back" do
      message = create_dm!(@conversation, :assistant, "Would you like it?")

      assert_no_enqueued_jobs do
        react(message, "action" => "react", "reaction" => "love", "emoji" => "❤️")
        assert_equal "❤️", message.reload.reaction
        react(message, "action" => "unreact")
        assert_nil message.reload.reaction
      end
    end

    test "deleted messages are ignored" do
      webhook = create_webhook!({ "sender" => { "id" => "customer-1" }, "message" => { "mid" => "gone", "is_deleted" => true } }, id: "gone")
      assert_no_difference("InstagramMessage.count") { ProcessIncomingMessageJob.perform_now(webhook.id) }
    end

    private

    def react(message, reaction)
      webhook = create_webhook!({ "reaction" => reaction.merge("mid" => message.platform_message_id) }, type: "reaction")
      ProcessReactionJob.perform_now(webhook.id)
    end
  end
end
