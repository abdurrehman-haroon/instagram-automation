module Messaging
  module Delivery
    class DirectMessenger
      def initialize(account: InstagramAccount.singleton, conversation: nil)
        @account = account
        @conversation = conversation
      end

      def send_text_message!(recipient_id:, text:)
        send_message!(
          recipient_id: recipient_id,
          message: { text: text }
        )
      end

      def send_quick_reply_message!(recipient_id:, text:, quick_replies:)
        send_message!(
          recipient_id: recipient_id,
          message: { text: text, quick_replies: quick_replies }
        )
      end

      # Meta opens the DM from the comment itself, so no conversation is needed yet.
      def send_private_reply!(comment_id:, text:)
        raise ArgumentError, "Instagram account is not connected" unless account.connected?

        client.post_json(account.messages_path, body: { recipient: { comment_id: comment_id }, message: { text: text } })
      end

      # Not a message, so the outbound policy has nothing to check. Meta drops it outside the reply window.
      def send_typing!(recipient_id:)
        raise ArgumentError, "Instagram account is not connected" unless account.connected?

        client.post_json(account.messages_path, body: { recipient: { id: recipient_id }, sender_action: "typing_on" })
      end

      def send_message!(recipient_id:, message:)
        raise ArgumentError, "Instagram account is not connected" unless account.connected?

        policy = Messaging::OutboundPolicy.new(
          channel: "instagram_dm",
          conversation: conversation,
          instagram_account: account,
          recipient_id: recipient_id,
          reply_text: message[:text] || message["text"]
        )
        if policy.blocked?
          Rails.logger.warn("instagram_dm.direct_send_blocked conversation_id=#{conversation&.id || '-'} reason=#{policy.blocking_reason}")
          raise Messaging::OutboundPolicy::BlockedError, policy.blocking_reason
        end

        client.post_json(account.messages_path, body: request_body(recipient_id: recipient_id, message: message))
      end

      private

      attr_reader :account, :conversation

      def client
        @client ||= MetaGraph::Client.new(access_token: account.messaging_access_token)
      end

      def request_body(recipient_id:, message:)
        {
          recipient: { id: recipient_id },
          message: message.compact
        }
      end
    end
  end
end
