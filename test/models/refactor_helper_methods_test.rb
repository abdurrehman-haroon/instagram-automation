require "test_helper"

class RefactorHelperMethodsTest < ActiveSupport::TestCase
  test "incoming webhook exposes normalized payload helpers" do
    webhook = IncomingWebhook.create!(
      source: "meta_instagram",
      object_type: "instagram",
      event_type: "message",
      entry_id: "entry-1",
      sender_id: "customer-1",
      recipient_id: "business-1",
      message_id: "mid-1",
      signature_valid: true,
      received_at: Time.current,
      payload: {
        "entry" => { "id" => "entry-1" },
        "event" => {
          "sender" => { "id" => "customer-1" },
          "message" => { "mid" => "mid-1", "text" => "hello" }
        }
      }
    )

    assert webhook.message_event?
    assert_equal "hello", webhook.message_payload.fetch("text")
    assert_equal "entry-1", webhook.entry_payload.fetch("id")
    assert_equal "mid-1", webhook.platform_event_id
  end

  test "external log payload persistence remains hidden behind payload accessor" do
    webhook = IncomingWebhook.create!(
      source: "meta_instagram",
      object_type: "instagram",
      event_type: "unknown",
      entry_id: "entry-1",
      signature_valid: true,
      received_at: Time.current,
      payload: { "raw" => true }
    )

    assert webhook.external_log.present?
    assert_equal true, webhook.reload.payload.fetch("raw")
  end

  test "message helper records llm metadata in retained metadata table" do
    message = create_message!

    message.record_llm_metadata!("provider" => "test", "latency_ms" => 12)

    assert_equal "test", message.reload.llm_metadata.fetch("provider")
    assert_equal 12, message.llm_metadata.fetch("latency_ms")
  end

  test "message failure helper owns failed status and disposition lookup" do
    message = create_message!

    message.mark_failed!(error: MetaGraph::Error.new("token expired"), response_payload: { "message_id" => "failed-1" })

    assert_equal "message_failed", message.status.slug
    assert_equal "token_error", message.disposition.slug
    assert_equal "failed-1", message.payload.fetch("message_id")
  end

  test "comment skip helper preserves status system and payload reason" do
    comment = InstagramComment.create!(
      comment_id: "comment-1",
      role: "customer",
      status: InstagramComment.status_by_slug!("comment_reply_skipped")
    )

    comment.mark_skipped!(reason: "missing_owned_media_context")

    assert_equal "comment_reply_skipped", comment.status.slug
    assert_equal "missing_owned_media_context", comment.payload.fetch("reason")
  end

  test "comment webhook helper populates direct identity columns" do
    webhook = comment_webhook(
      comment_id: "comment-direct-1",
      text: "price?",
      from_id: "commenter-direct",
      username: "direct_user",
      media_id: "media-direct"
    )
    comment = InstagramComment.create!(
      comment_id: "comment-direct-1",
      role: "customer",
      status: InstagramComment.status_by_slug!("comment_reply_skipped")
    )

    comment.apply_webhook_event!(webhook)

    assert_equal "comment-direct-1", comment.reload.platform_comment_id
    assert_equal "media-direct", comment.media_id
    assert_equal "commenter-direct", comment.commenter_id
    assert_equal "direct_user", comment.commenter_username
    assert_equal "price?", comment.comment_text
  end

  test "comment helpers prefer direct columns and fall back to payload" do
    direct_comment = InstagramComment.create!(
      comment_id: "comment-direct-values",
      role: "customer",
      status: InstagramComment.status_by_slug!("comment_reply_skipped"),
      platform_comment_id: "platform-direct",
      media_id: "media-direct",
      parent_comment_id: "parent-direct",
      commenter_id: "commenter-direct",
      commenter_username: "direct_user",
      comment_text: "direct text",
      payload: {
        "event" => {
          "media" => { "id" => "media-payload" },
          "comment" => {
            "id" => "comment-direct-values",
            "text" => "payload text",
            "parent_id" => "parent-payload",
            "from" => { "id" => "commenter-payload", "username" => "payload_user" }
          }
        }
      }
    )

    assert_equal "platform-direct", direct_comment.platform_comment_id_value
    assert_equal "media-direct", direct_comment.media_id
    assert_equal "parent-direct", direct_comment.parent_comment_id
    assert_equal "commenter-direct", direct_comment.commenter_id
    assert_equal "direct_user", direct_comment.commenter_username
    assert_equal "direct text", direct_comment.comment_text

    fallback_comment = InstagramComment.create!(
      comment_id: "comment-payload-values",
      role: "customer",
      status: InstagramComment.status_by_slug!("comment_reply_skipped"),
      payload: {
        "event" => {
          "media" => { "id" => "media-payload" },
          "comment" => {
            "id" => "comment-payload-values",
            "text" => "payload text",
            "parent_id" => "parent-payload",
            "from" => { "id" => "commenter-payload", "username" => "payload_user" }
          }
        }
      }
    )

    assert_equal "comment-payload-values", fallback_comment.platform_comment_id_value
    assert_equal "media-payload", fallback_comment.media_id
    assert_equal "parent-payload", fallback_comment.parent_comment_id
    assert_equal "commenter-payload", fallback_comment.commenter_id
    assert_equal "payload_user", fallback_comment.commenter_username
    assert_equal "payload text", fallback_comment.comment_text
  end

  test "comment duplicate detection uses direct parent ids" do
    parent = InstagramComment.create!(
      comment_id: "parent-comment-1",
      platform_comment_id: "platform-parent-1",
      role: "customer",
      status: InstagramComment.status_by_slug!("comment_reply_skipped")
    )
    InstagramComment.create!(
      comment_id: "assistant-comment-1",
      platform_comment_id: "assistant-comment-1",
      parent_comment_id: "platform-parent-1",
      role: "assistant",
      status: InstagramComment.status_by_slug!("comment_reply_sent")
    )

    assert parent.duplicate_replied?
  end

  test "conversation handoff helper records status transition" do
    conversation = create_conversation!
    initial_count = conversation.status_transitions.count

    conversation.activate_handoff!

    assert conversation.reload.handoff_active?
    assert_equal "handoff_active", conversation.status.slug
    assert_equal "handoff_active", conversation.disposition.slug
    assert_equal initial_count + 1, conversation.status_transitions.count
  end

  test "policy profile resolver still returns retained config tables" do
    MessagingPolicy.where(key: "default").update_all(is_active: false)
    PromptProfile.where(key: "default").update_all(is_active: false)

    MessagingPolicy.create!(
      key: "default",
      version: 99,
      is_active: true,
      name: "Test policy",
      policy: { "default_send_mode" => "dry_run" }
    )
    PromptProfile.create!(
      key: "default",
      version: 99,
      is_active: true,
      name: "Test profile",
      profile: { "max_context_messages" => 2 }
    )

    resolver = Policy::Resolve.new

    assert_equal "dry_run", resolver.messaging_policy.data.fetch("default_send_mode")
    assert_equal 2, resolver.prompt_profile.data.fetch("max_context_messages")
  end

  test "INSTAGRAM_SEND_REPLIES=false stops sending even when the saved policy is live" do
    mode = -> { Policy::Resolve.new.messaging_policy.data.fetch("default_send_mode") }

    with_env("INSTAGRAM_SEND_REPLIES" => "false") { assert_equal "dry_run", mode.call }
    MessagingPolicy.create!(key: "default", version: 50, name: "Live", is_active: true, policy: { "default_send_mode" => "live" })
    with_env("INSTAGRAM_SEND_REPLIES" => "false") { assert_equal "dry_run", mode.call }
    with_env("INSTAGRAM_SEND_REPLIES" => "true") { assert_equal "live", mode.call }
    with_env("INSTAGRAM_SEND_REPLIES" => nil) { assert_equal "live", mode.call }
  end

  private

  def create_message!
    conversation = create_conversation!
    InstagramMessage.create!(
      instagram_contact: conversation.instagram_contact,
      instagram_conversation: conversation,
      direction: "inbound",
      role: "customer",
      platform_message_id: "mid-#{SecureRandom.hex(4)}",
      content: "hello",
      status: InstagramMessage.status_by_slug!("message_received"),
      received_at: Time.current
    )
  end

  def create_conversation!
    contact = InstagramContact.create!(ig_scoped_user_id: "customer-#{SecureRandom.hex(4)}")
    InstagramConversation.create!(
      instagram_contact: contact,
      status: InstagramConversation.status_by_slug!("active"),
      disposition: InstagramConversation.status_by_slug!("active").dispositions.active.find_by(slug: "general")
    )
  end

  def comment_webhook(comment_id:, text:, from_id:, username:, media_id:)
    IncomingWebhook.create!(
      source: "meta_instagram",
      object_type: "instagram",
      event_type: "comment",
      entry_id: "entry-comment",
      sender_id: from_id,
      message_id: comment_id,
      signature_valid: true,
      received_at: Time.current,
      payload: {
        "entry" => { "id" => "entry-comment" },
        "field" => "comments",
        "event" => {
          "from" => { "id" => from_id, "username" => username },
          "media" => { "id" => media_id },
          "comment" => {
            "id" => comment_id,
            "text" => text,
            "from" => { "id" => from_id, "username" => username }
          }
        }
      }
    )
  end
end
