require "test_helper"

module Comments
  class PrivateReplyTest < ActiveJob::TestCase
    setup { connected_account }

    test "a price question gets a DM and a short public reply, and a yes in the DM moves the sale forward" do
      requests = process_comment("price?")

      assert_equal "/#{InstagramAccount.singleton.ig_user_id}/messages", requests.first.fetch(:path)
      assert_equal({ comment_id: "c1" }, requests.first.fetch(:body).fetch(:recipient))
      assert_includes requests.first.dig(:body, :message, :text), "asked about the price"
      assert_includes requests.first.dig(:body, :message, :text), Dms::ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER
      assert_equal [ "/c1/replies", ProcessInbound::SENT_DM_REPLY ], requests.last.values_at(:path, :message)
      comment = InstagramComment.find_by!(comment_id: "c1")
      assert comment.private_reply_sent_at
      assert_equal "comment_reply_sent", comment.status.slug

      conversation = InstagramContact.find_by!(ig_scoped_user_id: "user-1").instagram_conversations.first
      assert_equal "media-1", conversation.conversation_state["product_reference_value"]
      create_dm!(conversation, :customer, "yes please")
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: conversation).call
      plan = Workflow::StateResolver.new(
        current_state: conversation.conversation_state, batch: batch, latest_message: batch.latest_message,
        classification: Workflow::IntentClassifier.new(batch: batch).call
      ).plan
      assert_equal "collect_phone", plan["reply_objective"]
    end

    test "falls back to asking them to DM when Meta refuses the private reply" do
      requests = process_comment("price?") { raise MetaGraph::Error.new("no permission", code: 10) }

      assert_equal 1, requests.size
      assert_includes requests.first.fetch(:message), "Please DM us"
      assert_nil InstagramComment.find_by!(comment_id: "c1").private_reply_sent_at
      assert_equal 0, InstagramConversation.count
    end

    test "does not DM someone the team is already talking to, or when switched off" do
      create_conversation!(ig_id: "user-1", handoff_active: true, handoff_at: Time.current)
      assert_equal [ "/c1/replies" ], process_comment("price?").pluck(:path)

      MessagingPolicy.create!(key: "default", version: 99, name: "No DMs", is_active: true, policy: { "comment_private_replies" => false })
      assert_equal [ "/c2/replies" ], process_comment("price?", id: "c2", from: "user-2").pluck(:path)
    end

    test "Meta's echo of the DM does not pause the bot" do
      process_comment("price?")
      echo = create_webhook!({
        "sender" => { "id" => "biz" }, "recipient" => { "id" => "user-1" }, "message" => { "mid" => "dm-1", "text" => "Hi!", "is_echo" => true }
      }, id: "dm-1")

      Instagram::ProcessIncomingMessageJob.perform_now(echo.id)

      assert_not InstagramContact.find_by!(ig_scoped_user_id: "user-1").instagram_conversations.first.handoff_active?
    end

    private

    def process_comment(text, id: "c1", from: "user-1", &on_dm)
      requests = []
      client = Object.new
      client.define_singleton_method(:post_json) do |path, body:|
        on_dm&.call
        requests << { path: path, body: body }
        { "recipient_id" => from, "message_id" => "dm-1" }
      end
      client.define_singleton_method(:post) do |path, body:|
        requests << { path: path, message: body.fetch(:message) }
        { "id" => "reply-to-#{id}" }
      end
      author = { "id" => from, "username" => "buyer" }
      webhook = create_webhook!({ "from" => author, "media" => { "id" => "media-1" }, "comment" => { "id" => id, "text" => text, "from" => author } }, type: "comment", id: id)

      MetaGraph::Client.stub(:new, ->(**) { client }) { Instagram::ProcessIncomingCommentJob.perform_now(webhook.id) }
      requests
    end
  end
end
