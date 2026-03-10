require "securerandom"

module Instagram
  class ProcessIncomingMessageJob < ApplicationJob
    queue_as :default
    retry_on StandardError, wait: :polynomially_longer, attempts: 5

    def perform(incoming_webhook_id)
      incoming_webhook = IncomingWebhook.find_by(id: incoming_webhook_id)
      return unless incoming_webhook
      return unless incoming_webhook.event_type == "message"

      event = incoming_webhook.payload["event"] || {}
      message_payload = event["message"] || {}
      return if message_payload["is_echo"]

      Rails.logger.info("process_incoming_message.start webhook_id=#{incoming_webhook.id} message_id=#{message_payload['mid']}")

      account = InstagramAccount.singleton
      return unless account.connected?

      inbound_message = nil
      if message_payload["mid"].present?
        inbound_message = InstagramMessage.find_by(platform_message_id: message_payload["mid"], role: :customer)
      end

      if inbound_message.present?
        if assistant_reply_exists_for?(inbound_message)
          Rails.logger.info("Skipping already-processed inbound message mid=#{message_payload['mid']}")
          return
        end

        Rails.logger.info("Reusing existing inbound message for retry mid=#{message_payload['mid']} message_id=#{inbound_message.id}")
      else
        inbound_message = Instagram::MessageRecorder.new(account: account).record_incoming!(
          event: event,
          entry: incoming_webhook.payload["entry"] || {},
          payload: incoming_webhook.payload,
          incoming_webhook: incoming_webhook
        )
      end
      return unless inbound_message

      conversation = inbound_message.instagram_conversation

      llm_result = Llm::ComposeReply.new(
        conversation: conversation,
        inbound_message: inbound_message
      ).call

      Conversations::StateUpdater.new(
        conversation: conversation,
        inbound_message: inbound_message,
        llm_result: llm_result
      ).call

      reply_text = Conversations::ReplyGuardrails.new(
        reply_text: llm_result["reply_text"]
      ).call

      recipient_id = conversation.instagram_contact&.ig_scoped_user_id
      unless recipient_id.present?
        Rails.logger.error("process_incoming_message.missing_recipient conversation_id=#{conversation.id}")
        return
      end

      if send_replies_enabled?
        begin
          Instagram::SendReply.new(conversation: conversation).call(
            reply_text: reply_text,
            metadata: llm_result["llm_metadata"] || {},
            reply_to_platform_message_id: inbound_message.platform_message_id
          )
        rescue MetaGraph::Error => e
          Rails.logger.error("process_incoming_message.send_failed conversation_id=#{conversation.id} error=#{e.message}")
          Instagram::MessageRecorder.new(account: account).record_outgoing!(
            recipient_id: recipient_id,
            response_payload: {
              "message_id" => "failed-#{SecureRandom.hex(8)}",
              "error" => e.message
            },
            content: reply_text,
            in_reply_to_platform_message_id: inbound_message.platform_message_id,
            role: :assistant,
            status_slug: "message_failed",
            disposition_slug: failure_disposition_slug_for(error_message: e.message),
            llm_metadata: (llm_result["llm_metadata"] || {}).merge("send_error" => e.message)
          )
        end
      else
        Instagram::MessageRecorder.new(account: account).record_outgoing!(
          recipient_id: recipient_id,
          response_payload: {
            "message_id" => "dryrun-#{SecureRandom.hex(8)}"
          },
          content: reply_text,
          in_reply_to_platform_message_id: inbound_message.platform_message_id,
          role: :assistant,
          status_slug: "message_draft",
          llm_metadata: (llm_result["llm_metadata"] || {}).merge("send_skipped" => true)
        )
      end

      Rails.logger.info("process_incoming_message.done conversation_id=#{conversation.id} inbound_message_id=#{inbound_message.id}")
    end

    private

    def send_replies_enabled?
      ActiveModel::Type::Boolean.new.cast(
        ENV.fetch("INSTAGRAM_SEND_REPLIES", "true")
      )
    end

    def assistant_reply_exists_for?(inbound_message)
      InstagramMessage
        .includes(:external_log)
        .where(instagram_conversation_id: inbound_message.instagram_conversation_id, role: :assistant)
        .to_a
        .any? { |message| message.raw_payload["in_reply_to_platform_message_id"] == inbound_message.platform_message_id }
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
