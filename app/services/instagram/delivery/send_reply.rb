module Instagram
  module Delivery
    class SendReply
      def initialize(conversation:, account: nil)
        @conversation = conversation
        @account = account || InstagramAccount.singleton
        @policy_resolver = Instagram::Policies::PolicyResolver.new
      end

      def call(reply_text:, metadata: {}, quick_replies: nil, reply_to_platform_message_id: nil)
        recipient_id = conversation.instagram_contact&.ig_scoped_user_id
        raise ArgumentError, "Conversation missing Instagram contact recipient id" if recipient_id.blank?

        response = if quick_replies.present?
          Instagram::Delivery::DirectMessenger.new(account: account).send_quick_reply_message!(
            recipient_id: recipient_id,
            text: reply_text,
            quick_replies: quick_replies
          )
        else
          Instagram::Delivery::DirectMessenger.new(account: account).send_text_message!(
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

        Instagram::Recorders::MessageRecorder.new(account: account).record_outgoing!(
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
