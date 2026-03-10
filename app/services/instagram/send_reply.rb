module Instagram
  class SendReply
    def initialize(conversation:, account: nil)
      @conversation = conversation
      @account = account || InstagramAccount.singleton
    end

    def call(reply_text:, metadata: {}, reply_to_platform_message_id: nil)
      recipient_id = conversation.instagram_contact&.ig_scoped_user_id
      raise ArgumentError, "Conversation missing Instagram contact recipient id" if recipient_id.blank?

      response = Instagram::DirectMessenger.new(account: account).send_text_message!(
        recipient_id: recipient_id,
        text: reply_text
      )

      Instagram::MessageRecorder.new(account: account).record_outgoing!(
        recipient_id: recipient_id,
        response_payload: response,
        content: reply_text,
        in_reply_to_platform_message_id: reply_to_platform_message_id,
        role: :assistant,
        status_slug: "message_sent",
        llm_metadata: metadata
      )
    rescue MetaGraph::Error => e
      Rails.logger.error("Instagram send reply failed conversation_id=#{conversation.id}: #{e.message}")
      raise
    end

    private

    attr_reader :conversation, :account
  end
end
