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
      return if message_payload.blank?

      Rails.logger.info("process_incoming_message.start webhook_id=#{incoming_webhook.id} message_id=#{message_payload['mid']} echo=#{message_payload['is_echo']}")

      account = InstagramAccount.singleton
      return unless account.connected?

      if ActiveModel::Type::Boolean.new.cast(message_payload["is_echo"])
        persist_echo_message!(incoming_webhook: incoming_webhook, event: event, message_payload: message_payload, account: account)
        return
      end

      inbound_message = find_existing_customer_message(message_payload: message_payload)
      unless inbound_message
        inbound_message = Instagram::Recorders::MessageRecorder.new(account: account).record_incoming!(
          event: event,
          entry: incoming_webhook.payload["entry"] || {},
          payload: incoming_webhook.payload,
          incoming_webhook: incoming_webhook
        )
      end
      return unless inbound_message

      result = Instagram::Turns::AssistantTurnProcessor.new(
        inbound_message: inbound_message,
        account: account
      ).call

      if result.reenqueue?
        wait_until = result.reenqueue_at || Time.current + fallback_coalesce_window
        self.class.set(wait_until: wait_until).perform_later(incoming_webhook.id)
      end

      Rails.logger.info("process_incoming_message.done conversation_id=#{inbound_message.instagram_conversation_id} inbound_message_id=#{inbound_message.id} status=#{result.status}")
    end

    private

    def persist_echo_message!(incoming_webhook:, event:, message_payload:, account:)
      existing_message = find_existing_outbound_message(message_payload: message_payload)
      if existing_message
        Rails.logger.info("process_incoming_message.echo_exists webhook_id=#{incoming_webhook.id} message_id=#{existing_message.platform_message_id}")
        return
      end

      message = Instagram::Recorders::MessageRecorder.new(account: account).record_echo_outgoing!(
        event: event,
        entry: incoming_webhook.payload["entry"] || {},
        payload: incoming_webhook.payload,
        incoming_webhook: incoming_webhook
      )

      Rails.logger.info("process_incoming_message.echo_recorded conversation_id=#{message&.instagram_conversation_id} message_id=#{message&.id}")
    end

    def fallback_coalesce_window
      Instagram::Policies::PolicyResolver.new.messaging_policy.data.fetch("coalesce_seconds").seconds
    end

    def find_existing_customer_message(message_payload:)
      mid = message_payload["mid"].presence
      return if mid.blank?

      InstagramMessage.find_by(platform_message_id: mid, role: :customer)
    end

    def find_existing_outbound_message(message_payload:)
      mid = message_payload["mid"].presence
      return if mid.blank?

      InstagramMessage.find_by(platform_message_id: mid)
    end
  end
end
