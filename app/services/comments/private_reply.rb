module Comments
  # Starts a DM with someone who asked a question in the comments.
  # Meta allows one such message per comment, and no follow-up until they answer, so it ends with a question.
  class PrivateReply
    TEXT = "Hi! You asked about %{topic} on our post, and we’re happy to help here. Would you like to go ahead with the item in that post? If you mean a different item, just send us its post or product link.".freeze

    def initialize(account:)
      @account = account
    end

    # Returns true when the commenter has a DM from us. False means the caller should ask them to DM instead.
    def call(comment:, topic:)
      return true if comment.private_reply_sent_at.present?
      return false unless enabled?

      contact = comment.instagram_contact
      conversation = contact&.instagram_conversations&.first
      return false if contact.nil? || conversation&.handoff_active?

      # Dms::ProcessInbound#persist_echo_message! takes the same lock, so Meta's echo of this DM waits until it is saved.
      (conversation || contact).with_lock { send_and_record!(comment: comment, contact: contact, topic: topic) }
      true
    rescue MetaGraph::Error => e
      Rails.logger.warn("instagram_comment.private_reply_failed comment_id=#{comment.comment_id} error=#{e.message}")
      false
    end

    private

    attr_reader :account

    def enabled?
      policy = Policy::Resolve.new.messaging_policy.data
      policy.fetch("default_send_mode") == "live" && policy.fetch("comment_private_replies")
    end

    def send_and_record!(comment:, contact:, topic:)
      text = [ format(TEXT, topic: topic), Dms::ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER ].join("\n\n")
      response = Messaging::Delivery::DirectMessenger.new(account: account).send_private_reply!(comment_id: comment.comment_id, text: text)
      message = Dms::Recorder.new(account: account).record_outbound!(
        recipient_id: response["recipient_id"].presence || contact.ig_scoped_user_id,
        response_payload: response,
        content: text,
        in_reply_to_platform_message_id: comment.comment_id,
        llm_metadata: { "comment_private_reply" => true }
      )
      comment.update!(private_reply_sent_at: Time.current)
      remember_post!(message.instagram_conversation, comment)
    end

    # So that "yes" or "price?" in the DM is understood to be about the post they commented on.
    def remember_post!(conversation, comment)
      conversation.update!(
        conversation_state: conversation.conversation_state.merge(
          "conversation_kind" => "product_intake",
          "product_reference_type" => "instagram_reference",
          "product_reference_value" => comment.media_id,
          "product_reference_metadata" => {
            "source" => "instagram", "route" => "post_comment", "content_type" => "post",
            "media_id" => comment.media_id, "title" => "Post they commented on"
          },
          "buyer_intent_strength" => "none",
          "ready_for_human_followup" => false,
          "stage" => "needs_buyer_intent",
          "last_objective" => "acknowledge_reference_wait_for_intent"
        )
      )
    end
  end
end
