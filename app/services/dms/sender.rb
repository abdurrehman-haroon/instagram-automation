module Dms
  class Sender
    def initialize(conversation:, account: InstagramAccount.singleton, recorder: nil)
      @conversation = conversation
      @account = account
      @recorder = recorder || Dms::Recorder.new(account: account)
    end

    def call(reply_text:, metadata: {}, quick_replies: nil, reply_to_platform_message_id: nil, message_type: nil)
      @message_type = message_type
      recipient_id = conversation.instagram_contact&.ig_scoped_user_id
      raise ArgumentError, "Conversation missing Instagram contact recipient id" if recipient_id.blank?

      if live_send?
        send_live_reply!(
          recipient_id: recipient_id,
          reply_text: reply_text,
          metadata: metadata,
          quick_replies: quick_replies,
          reply_to_platform_message_id: reply_to_platform_message_id
        )
      else
        record_draft!(
          recipient_id: recipient_id,
          reply_text: reply_text,
          metadata: metadata,
          quick_replies: quick_replies,
          reply_to_platform_message_id: reply_to_platform_message_id
        )
      end
    rescue MetaGraph::Error => e
      Rails.logger.error("instagram_dm.send_failed conversation_id=#{conversation.id} error=#{e.message}")
      record_failed!(
        recipient_id: recipient_id,
        reply_text: reply_text,
        metadata: metadata,
        quick_replies: quick_replies,
        reply_to_platform_message_id: reply_to_platform_message_id,
        error_message: e.message
      ) if recipient_id.present?
      raise
    end

    # Shows "typing..." in the customer's chat while the reply is written. Nothing is saved, and a failure
    # only costs the indicator, so it is logged and the reply goes on.
    def show_typing
      recipient_id = conversation.instagram_contact&.ig_scoped_user_id
      return if recipient_id.blank? || !live_send?

      Messaging::Delivery::DirectMessenger.new(account: account, conversation: conversation).send_typing!(recipient_id: recipient_id)
    rescue MetaGraph::Error, ArgumentError => e
      Rails.logger.warn("instagram_dm.typing_failed conversation_id=#{conversation.id} error=#{e.class}")
    end

    private

    attr_reader :account, :conversation, :message_type, :recorder

    def live_send?
      DmSetting.current.send_replies?
    end

    def send_live_reply!(recipient_id:, reply_text:, metadata:, quick_replies:, reply_to_platform_message_id:)
      policy = Messaging::OutboundPolicy.new(
        channel: "instagram_dm",
        conversation: conversation,
        instagram_account: account,
        recipient_id: recipient_id,
        reply_text: reply_text
      )
      if policy.blocked?
        Rails.logger.warn("instagram_dm.outbound_blocked conversation_id=#{conversation.id} reason=#{policy.blocking_reason}")
        raise Messaging::OutboundPolicy::BlockedError, policy.blocking_reason
      end

      response = if quick_replies.present?
        Messaging::Delivery::DirectMessenger.new(account: account, conversation: conversation).send_quick_reply_message!(
          recipient_id: recipient_id,
          text: reply_text,
          quick_replies: quick_replies
        )
      else
        Messaging::Delivery::DirectMessenger.new(account: account, conversation: conversation).send_text_message!(
          recipient_id: recipient_id,
          text: reply_text
        )
      end

      recorder.record_outbound!(
        message_type: message_type,
        recipient_id: recipient_id,
        response_payload: response,
        content: reply_text,
        in_reply_to_platform_message_id: reply_to_platform_message_id,
        role: :assistant,
        status_slug: "message_sent",
        llm_metadata: enriched_metadata(metadata: metadata, quick_replies: quick_replies)
      )
    end

    def record_draft!(recipient_id:, reply_text:, metadata:, quick_replies:, reply_to_platform_message_id:)
      recorder.record_outbound!(
        message_type: message_type,
        recipient_id: recipient_id,
        response_payload: {
          "message_id" => "dryrun-#{SecureRandom.hex(8)}",
          "quick_replies" => quick_replies
        }.compact,
        content: reply_text,
        in_reply_to_platform_message_id: reply_to_platform_message_id,
        role: :assistant,
        status_slug: "message_draft",
        llm_metadata: enriched_metadata(metadata: metadata, quick_replies: quick_replies).merge("send_skipped" => true)
      )
    end

    def record_failed!(recipient_id:, reply_text:, metadata:, quick_replies:, reply_to_platform_message_id:, error_message:)
      recorder.record_outbound!(
        message_type: message_type,
        recipient_id: recipient_id,
        response_payload: {
          "message_id" => "failed-#{reply_to_platform_message_id || SecureRandom.hex(8)}",
          "error" => error_message,
          "quick_replies" => quick_replies
        }.compact,
        content: reply_text,
        in_reply_to_platform_message_id: reply_to_platform_message_id,
        role: :assistant,
        status_slug: "message_failed",
        disposition_slug: Messaging::FailureDisposition.slug_for(error_message: error_message),
        llm_metadata: enriched_metadata(metadata: metadata, quick_replies: quick_replies).merge("send_error" => error_message)
      )
    end

    def enriched_metadata(metadata:, quick_replies:)
      result = metadata || {}
      result.merge(
        "quick_reply_titles" => Array(quick_replies).map { |item| item["title"] || item[:title] }.compact
      )
    end
  end
end
