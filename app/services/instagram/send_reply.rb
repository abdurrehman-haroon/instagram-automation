module Instagram
  class SendReply
    def initialize(conversation:, account: nil)
      @conversation = conversation
      @account = account || conversation.instagram_account
    end

    def call(reply_text:, metadata: {}, reply_to_external_message_id: nil)
      raise ArgumentError, "Conversation missing Instagram user id" if conversation.instagram_user_id.blank?
      response = Instagram::DirectMessenger.new(account: account).send_text_message!(
        recipient_id: conversation.instagram_user_id,
        text: reply_text
      )

      Instagram::MessageRecorder.new(account: account).record_outgoing!(
        recipient_id: conversation.instagram_user_id,
        response_payload: response,
        text: reply_text,
        reply_to_platform_message_id: reply_to_external_message_id,
        role: "assistant",
        status: "sent",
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
