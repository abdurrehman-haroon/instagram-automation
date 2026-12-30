module Dms
  # Everything the bot sends in a DM goes through here. It sends the reply to Instagram and records it:
  # as sent, as a draft in dry run, or as not sent when Meta refuses it.
  class Sender
    # Tells the customer it is the bot writing and not the team, who answer in the same chat.
    BOT_NAME = "Faradini Assistant 🤖".freeze
    SIGN_OFF = "– #{BOT_NAME}".freeze
    # What Instagram takes in one message.
    MAX_BYTES = 1000

    def initialize(conversation:, account: InstagramAccount.singleton)
      @conversation = conversation
      @account = account
    end

    # comment_id: the first DM to someone who commented, which Meta opens from the comment itself.
    def call(reply_text:, metadata: {}, quick_replies: nil, reply_to_platform_message_id: nil, message_type: nil, comment_id: nil)
      raise ArgumentError, "Reply is blank" if reply_text.blank?

      button_titles = Array(quick_replies).filter_map { |button| button["title"] || button[:title] }
      metadata = (metadata || {}).merge("quick_reply_titles" => button_titles)

      unless DmSetting.current.send_replies?
        message = build_message("dryrun-#{SecureRandom.hex(8)}", content: reply_text, reply_to: reply_to_platform_message_id,
          message_type: message_type, metadata: metadata.merge("send_skipped" => true))
        message.mark_draft!(response_payload: { "message_id" => message.platform_message_id, "quick_replies" => quick_replies }.compact)
        return message
      end

      raise ArgumentError, "Instagram account is not connected" unless account.connected?

      recipient = comment_id ? { comment_id: comment_id } : { id: recipient_id }
      response = client.post_json(account.messages_path, body: {
        recipient: recipient,
        message: { text: signed(reply_text), quick_replies: quick_replies.presence }.compact
      })
      message = build_message(response["message_id"], content: reply_text, reply_to: reply_to_platform_message_id,
        message_type: message_type, metadata: metadata)
      message.mark_sent!(response_payload: response)
      message
    rescue MetaGraph::Error => e
      Rails.logger.error("instagram_dm.send_failed conversation_id=#{conversation.id} error=#{e.message}")
      record_not_sent!(error_message: e.message, reply_to_platform_message_id: reply_to_platform_message_id, reply_text: reply_text, metadata: metadata, quick_replies: quick_replies)
      raise
    end

    # Shown as "Not sent" in the chat, so the team can see what the customer never got.
    # One record per customer message, however often the job is retried.
    def record_not_sent!(error_message:, reply_to_platform_message_id:, reply_text: nil, metadata: {}, quick_replies: nil)
      message = build_message(
        "failed-#{reply_to_platform_message_id || SecureRandom.hex(8)}",
        content: reply_text, reply_to: reply_to_platform_message_id, metadata: (metadata || {}).merge("send_error" => error_message)
      )
      message.mark_failed!(error: error_message, response_payload: { "message_id" => message.platform_message_id, "error" => error_message, "quick_replies" => quick_replies }.compact)
      message
    end

    # Shows "typing..." in the customer's chat while the reply is written. Nothing is saved, and a failure
    # only costs the indicator, so it is logged and the reply goes on. Meta drops it outside the reply window.
    def show_typing
      return unless DmSetting.current.send_replies?

      client.post_json(account.messages_path, body: { recipient: { id: recipient_id }, sender_action: "typing_on" })
    rescue MetaGraph::Error => e
      Rails.logger.warn("instagram_dm.typing_failed conversation_id=#{conversation.id} error=#{e.class}")
    end

    private

    attr_reader :account, :conversation

    # Only the message on Instagram has the sign-off. The saved one doesn't, so the AI never reads or copies it.
    # The first message already introduces the assistant, and a message at Instagram's limit goes out without it.
    def signed(text)
      return text if text.include?(BOT_NAME)

      signed = "#{text}\n\n#{SIGN_OFF}"
      signed.bytesize > MAX_BYTES ? text : signed
    end

    def build_message(platform_message_id, content:, reply_to:, metadata:, message_type: nil)
      sent_at = Time.current
      conversation.update!(last_message_at: sent_at)
      message = conversation.instagram_messages.find_or_initialize_by(platform_message_id: platform_message_id)
      message.assign_attributes(
        instagram_contact: conversation.instagram_contact,
        direction: "outbound",
        role: "assistant",
        content: content,
        in_reply_to_platform_message_id: reply_to,
        message_type: message_type || "text",
        sent_at: sent_at,
        llm_metadata: metadata
      )
      message
    end

    def recipient_id
      conversation.instagram_contact.ig_scoped_user_id
    end

    def client
      @client ||= MetaGraph::Client.new(access_token: account.access_token)
    end
  end
end
