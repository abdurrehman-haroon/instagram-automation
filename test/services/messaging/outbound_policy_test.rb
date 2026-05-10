require "test_helper"

module Messaging
  class OutboundPolicyTest < ActiveSupport::TestCase
    test "blocks dm without conversation" do
      policy = OutboundPolicy.new(channel: "instagram_dm", conversation: nil, recipient_id: "user-id")

      assert policy.blocked?
      assert_equal "missing_conversation", policy.blocking_reason
    end

    test "blocks dm without recipient" do
      conversation = instagram_conversation
      policy = OutboundPolicy.new(channel: "instagram_dm", conversation: conversation, recipient_id: nil)

      assert policy.blocked?
      assert_equal "missing_recipient", policy.blocking_reason
    end

    test "allows dm with conversation and recipient" do
      conversation = instagram_conversation
      policy = OutboundPolicy.new(channel: "instagram_dm", conversation: conversation, recipient_id: "user-id", reply_text: "Hello")

      assert policy.allowed?
    end

    test "blocks dm with blank reply" do
      conversation = instagram_conversation
      policy = OutboundPolicy.new(channel: "instagram_dm", conversation: conversation, recipient_id: "user-id", reply_text: " ")

      assert policy.blocked?
      assert_equal "blank_reply", policy.blocking_reason
    end

    test "blocks comment missing media context" do
      comment = instagram_comment(payload: { "event" => { "comment" => { "id" => "c1", "text" => "price?" } } })
      policy = OutboundPolicy.new(channel: "instagram_comment", comment: comment, parent_comment_id: "c1", reply_text: "DM us")

      assert policy.blocked?
      assert_equal "missing_owned_media_context", policy.blocking_reason
    end

    test "blocks business echo comment" do
      account = connected_account
      comment = instagram_comment(payload: {
        "event" => {
          "from" => { "id" => account.ig_user_id },
          "media" => { "id" => "media-1" },
          "comment" => { "id" => "c1", "text" => "hello" }
        }
      })
      policy = OutboundPolicy.new(channel: "instagram_comment", comment: comment, instagram_account: account, parent_comment_id: "c1", reply_text: "DM us")

      assert policy.blocked?
      assert_equal "business_echo_comment", policy.blocking_reason
    end

    test "blocks blank comment reply" do
      comment = instagram_comment
      policy = OutboundPolicy.new(channel: "instagram_comment", comment: comment, parent_comment_id: comment.comment_id, reply_text: " ")

      assert policy.blocked?
      assert_equal "blank_reply", policy.blocking_reason
    end

    test "allows valid comment reply context" do
      comment = instagram_comment
      policy = OutboundPolicy.new(channel: "instagram_comment", comment: comment, parent_comment_id: comment.comment_id, reply_text: "Please DM us.")

      assert policy.allowed?
    end

    private

    def instagram_conversation
      contact = InstagramContact.create!(ig_scoped_user_id: "user-#{SecureRandom.hex(4)}")
      InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)
    end

    def instagram_comment(payload: nil)
      InstagramComment.create!(
        comment_id: "comment-#{SecureRandom.hex(4)}",
        role: "customer",
        status: InstagramComment.status_by_slug!("comment_reply_skipped"),
        payload: payload || {
          "event" => {
            "from" => { "id" => "commenter-1" },
            "media" => { "id" => "media-1" },
            "comment" => { "id" => "comment-1", "text" => "price?" }
          }
        }
      )
    end
  end
end
