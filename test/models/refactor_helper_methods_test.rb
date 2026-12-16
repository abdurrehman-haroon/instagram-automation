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
      received_at: Time.current,
      payload: { "raw" => true }
    )

    assert_equal [ "payload" ], webhook.external_logs.map(&:kind)
    assert_equal true, webhook.reload.payload.fetch("raw")
  end

  test "a message keeps what the AI returned in its own log, next to the payload" do
    message = create_message!

    message.update!(payload: { "message_id" => "mid-1" }, llm_metadata: { "provider" => "test", "latency_ms" => 12 })

    assert_equal %w[llm payload], message.external_logs.map(&:kind).sort
    assert_equal "mid-1", message.reload.payload.fetch("message_id")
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

  test "INSTAGRAM_SEND_REPLIES=false stops sending even when the saved setting is on" do
    settings = DmSetting.current
    settings.update!(send_replies: true)

    with_env("INSTAGRAM_SEND_REPLIES" => "false") { assert_not settings.send_replies? }
    with_env("INSTAGRAM_SEND_REPLIES" => "true") { assert settings.send_replies? }
    with_env("INSTAGRAM_SEND_REPLIES" => nil) { assert settings.send_replies? }

    settings.update!(send_replies: false)
    with_env("INSTAGRAM_SEND_REPLIES" => "true") { assert_not settings.send_replies? }
    assert_not settings.comment_private_replies?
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
