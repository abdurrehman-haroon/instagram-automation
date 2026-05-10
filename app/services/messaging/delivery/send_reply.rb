module Messaging
  module Delivery
    class SendReply
      def initialize(conversation:, account: nil)
        @conversation = conversation
        @account = account || InstagramAccount.singleton
        @policy_resolver = Policy::Resolve.new
      end

      def call(reply_text:, metadata: {}, quick_replies: nil, reply_to_platform_message_id: nil)
        recipient_id = conversation.instagram_contact&.ig_scoped_user_id
        raise ArgumentError, "Conversation missing Instagram contact recipient id" if recipient_id.blank?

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

        enriched_metadata = metadata || {}
        if messaging_policy.data.fetch("include_quick_reply_titles")
          enriched_metadata = enriched_metadata.merge(
            "quick_reply_titles" => Array(quick_replies).map { |item| item["title"] || item[:title] }.compact
          )
        end

        Messaging::RecordMessage.new(account: account).record_outgoing!(
          recipient_id: recipient_id,
          response_payload: response,
          content: reply_text,
          in_reply_to_platform_message_id: reply_to_platform_message_id,
          role: :assistant,
          status_slug: "message_sent",
          llm_metadata: enriched_metadata
        )
      rescue MetaGraph::Error => e
        Rails.logger.error("Instagram send reply failed conversation_id=#{conversation.id}: #{e.message}")
        raise
      end

      private

      attr_reader :conversation, :account, :policy_resolver

      def messaging_policy
        @messaging_policy ||= policy_resolver.messaging_policy
      end
    end
  end
end
