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
      comment = instagram_comment(media_id: nil)
      policy = OutboundPolicy.new(channel: "instagram_comment", comment: comment, parent_comment_id: "c1", reply_text: "DM us")

      assert policy.blocked?
      assert_equal "missing_owned_media_context", policy.blocking_reason
    end

    test "blocks business echo comment" do
      account = connected_account
      comment = instagram_comment(commenter_id: account.ig_user_id)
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

    def instagram_comment(media_id: "media-1", commenter_id: "commenter-1")
      InstagramComment.create!(
        comment_id: "comment-#{SecureRandom.hex(4)}",
        role: "customer",
        status: InstagramComment.status_by_slug!("comment_reply_skipped"),
        media_id: media_id,
        commenter_id: commenter_id,
        comment_text: "price?"
      )
    end
  end
end
