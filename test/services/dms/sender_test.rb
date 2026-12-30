require "test_helper"

module Dms
  class SenderTest < ActiveSupport::TestCase
    setup do
      connected_account
      DmSetting.current.update!(send_replies: true)
      @conversation = create_conversation!(ig_id: "customer-1")
    end

    test "sends the reply with its buttons and records it as sent" do
      bodies = []
      graph = Object.new
      graph.define_singleton_method(:post_json) { |_path, body:| bodies << body and { "message_id" => "mid-reply" } }

      message = MetaGraph::Client.stub(:new, ->(**) { graph }) do
        Sender.new(conversation: @conversation).call(
          reply_text: "Which city?", quick_replies: [ { "content_type" => "text", "title" => "Lahore", "payload" => "city" } ],
          metadata: { "model" => "test" }, reply_to_platform_message_id: "mid-question"
        )
      end

      assert_equal({ id: "customer-1" }, bodies.first[:recipient])
      assert_equal "Which city?\n\n– Faradini Assistant 🤖", bodies.first.dig(:message, :text)
      assert_equal "Which city?", message.content
      assert_equal "Lahore", bodies.first.dig(:message, :quick_replies, 0, "title")
      message.reload
      assert_equal [ "mid-reply", "message_sent", "mid-question" ], [ message.platform_message_id, message.status.slug, message.in_reply_to_platform_message_id ]
      assert_equal [ "Lahore" ], message.llm_metadata["quick_reply_titles"]
      assert_equal "test", message.llm_metadata["model"]
    end

    test "the first message, which introduces the assistant, and one at Instagram's limit get no sign-off" do
      texts = []
      graph = Object.new
      graph.define_singleton_method(:post_json) { |_path, body:| texts << body.dig(:message, :text) and { "message_id" => SecureRandom.hex(4) } }
      first = "Hi!\n\n#{ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER}"
      longest = "a" * Sender::MAX_BYTES

      MetaGraph::Client.stub(:new, ->(**) { graph }) { [ first, longest ].each { |text| Sender.new(conversation: @conversation).call(reply_text: text) } }

      assert_equal [ first, longest ], texts
      assert_operator OrderCheck::MAX_BYTES + "\n\n#{Sender::SIGN_OFF}".bytesize, :<=, Sender::MAX_BYTES
    end

    test "in dry run the reply is saved as a draft and nothing is sent" do
      DmSetting.current.update!(send_replies: false)

      message = MetaGraph::Client.stub(:new, ->(**) { raise "should not send" }) do
        Sender.new(conversation: @conversation).call(reply_text: "Hi!")
      end

      assert_equal "message_draft", message.reload.status.slug
      assert message.llm_metadata["send_skipped"]
    end

    test "a refused reply is recorded once as not sent, however often it is tried" do
      graph = Object.new
      graph.define_singleton_method(:post_json) { |*, **| raise MetaGraph::Error, "token expired" }

      2.times do
        MetaGraph::Client.stub(:new, ->(**) { graph }) do
          assert_raises(MetaGraph::Error) { Sender.new(conversation: @conversation).call(reply_text: "Hi!", reply_to_platform_message_id: "mid-1") }
        end
      end

      failed = @conversation.instagram_messages.where(platform_message_id: "failed-mid-1")
      assert_equal 1, failed.count
      assert_equal [ "message_failed", "token_error", "Hi!" ], [ failed.first.status.slug, failed.first.disposition.slug, failed.first.content ]
    end
  end
end
