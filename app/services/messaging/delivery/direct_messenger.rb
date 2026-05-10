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

        client.post_json("/me/messages", body: request_body(recipient_id: recipient_id, message: message))
      end

      private

      attr_reader :account, :conversation

      def client
        @client ||= MetaGraph::Client.new(access_token: messaging_access_token)
      end

      def messaging_access_token
        return account.page_access_token if account.page_access_token.present?

        page_access_token_from_graph
      end

      def page_access_token_from_graph
        response = MetaGraph::Client.new(access_token: account.access_token).get("/me/accounts")
        page = resolve_page(Array(response["data"]))
        token = page&.dig("access_token").to_s
        raise MetaGraph::Error, "Could not resolve Page access token for messaging" if token.blank?

        persist_page_context!(page: page, token: token)
        token
      end

      def persist_page_context!(page:, token:)
        return unless account.persisted?

        updates = {}
        updates[:facebook_page_id] = page["id"].to_s if account.facebook_page_id.blank? && page["id"].present?
        updates[:page_access_token] = token if account.page_access_token.blank?
        return if updates.empty?

        account.update_columns(updates)
      rescue StandardError
        nil
      end

      def request_body(recipient_id:, message:)
        {
          recipient: { id: recipient_id },
          message: message.compact,
          messaging_type: "RESPONSE"
        }
      end

      def resolve_page(pages)
        return pages.find { |page| page["id"].to_s == ENV["FACEBOOK_PAGE_ID"].to_s } if ENV["FACEBOOK_PAGE_ID"].present?

        pages.find { |page| Array(page["tasks"]).include?("MESSAGING") } || pages.first
      end
    end
  end
end
