module Instagram
  module Delivery
    class ReplyDispatcher
      def initialize(account:, conversation:, messaging_policy:)
        @account = account
        @conversation = conversation
        @messaging_policy = messaging_policy
      end

      def call(reply_text:, llm_result:, quick_replies:, reply_to_platform_message_id:)
        recipient_id = conversation.instagram_contact&.ig_scoped_user_id
        unless recipient_id.present?
          Rails.logger.error("assistant_turn_processor.missing_recipient conversation_id=#{conversation.id}")
          return
        end

        if send_replies_enabled?
          Instagram::Delivery::SendReply.new(conversation: conversation, account: account).call(
            reply_text: reply_text,
            metadata: llm_result["llm_metadata"] || {},
            quick_replies: quick_replies,
            reply_to_platform_message_id: reply_to_platform_message_id
          )
        else
          record_draft_message!(
            recipient_id: recipient_id,
            reply_text: reply_text,
            reply_to_platform_message_id: reply_to_platform_message_id,
            quick_replies: quick_replies,
            llm_result: llm_result
          )
        end
      rescue MetaGraph::Error => e
        Rails.logger.error("assistant_turn_processor.send_failed conversation_id=#{conversation.id} error=#{e.message}")
        record_failed_message!(
          recipient_id: recipient_id,
          reply_text: reply_text,
          reply_to_platform_message_id: reply_to_platform_message_id,
          quick_replies: quick_replies,
          llm_result: llm_result,
          error_message: e.message
        )
      end

      private

      attr_reader :account, :conversation, :messaging_policy

      def send_replies_enabled?
        messaging_policy.data.fetch("default_send_mode") == "live"
      end

      def record_draft_message!(recipient_id:, reply_text:, reply_to_platform_message_id:, quick_replies:, llm_result:)
        Instagram::Recorders::MessageRecorder.new(account: account).record_outgoing!(
          recipient_id: recipient_id,
          response_payload: {
            "message_id" => "dryrun-#{SecureRandom.hex(8)}",
            "quick_replies" => quick_replies
          }.compact,
          content: reply_text,
          in_reply_to_platform_message_id: reply_to_platform_message_id,
          role: :assistant,
          status_slug: "message_draft",
          llm_metadata: (llm_result["llm_metadata"] || {}).merge("send_skipped" => true)
        )
      end

      def record_failed_message!(recipient_id:, reply_text:, reply_to_platform_message_id:, quick_replies:, llm_result:, error_message:)
        Instagram::Recorders::MessageRecorder.new(account: account).record_outgoing!(
          recipient_id: recipient_id,
          response_payload: {
            "message_id" => "failed-#{SecureRandom.hex(8)}",
            "error" => error_message,
            "quick_replies" => quick_replies
          }.compact,
          content: reply_text,
          in_reply_to_platform_message_id: reply_to_platform_message_id,
          role: :assistant,
          status_slug: "message_failed",
          disposition_slug: failure_disposition_slug_for(error_message: error_message),
          llm_metadata: (llm_result["llm_metadata"] || {}).merge("send_error" => error_message)
        )
      end

      def failure_disposition_slug_for(error_message:)
        text = error_message.to_s.downcase
        return "permission_error" if text.include?("permission") || text.include?("capability")
        return "token_error" if text.include?("token") || text.include?("oauth")
        return "rate_limit" if text.include?("rate") || text.include?("throttle")
        return "network_error" if text.include?("timeout") || text.include?("network") || text.include?("connection")

        "unknown_error"
      end
    end
  end
end
