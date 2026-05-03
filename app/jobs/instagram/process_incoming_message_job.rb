module Instagram
  class ProcessIncomingMessageJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0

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
        inbound_message = Messaging::RecordMessage.new(account: account).record_incoming!(
          event: event,
          entry: incoming_webhook.payload["entry"] || {},
          payload: incoming_webhook.payload,
          incoming_webhook: incoming_webhook
        )
      end
      return unless inbound_message

      result = Workflow::ProcessTurn.new(
        inbound_message: inbound_message,
        account: account
      ).call

      if result.reenqueue?
        wait_until = result.reenqueue_at || Time.current + fallback_coalesce_window
        self.class.set(wait_until: wait_until).perform_later(incoming_webhook.id)
      end

      Rails.logger.info("process_incoming_message.done conversation_id=#{inbound_message.instagram_conversation_id} inbound_message_id=#{inbound_message.id} status=#{result.status}")
    rescue MetaGraph::Error
      raise
    rescue StandardError => e
      record_processing_failure!(account: account, inbound_message: inbound_message, error: e)
      raise
    end

    private

    def persist_echo_message!(incoming_webhook:, event:, message_payload:, account:)
      existing_message = find_existing_outbound_message(message_payload: message_payload)
      if existing_message
        Rails.logger.info("process_incoming_message.echo_exists webhook_id=#{incoming_webhook.id} message_id=#{existing_message.platform_message_id}")
        return
      end

      message = Messaging::RecordMessage.new(account: account).record_echo_outgoing!(
        event: event,
        entry: incoming_webhook.payload["entry"] || {},
        payload: incoming_webhook.payload,
        incoming_webhook: incoming_webhook
      )

      Rails.logger.info("process_incoming_message.echo_recorded conversation_id=#{message&.instagram_conversation_id} message_id=#{message&.id}")
    end

    def fallback_coalesce_window
      Policy::Resolve.new.messaging_policy.data.fetch("coalesce_seconds").seconds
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

    def record_processing_failure!(account:, inbound_message:, error:)
      return unless account && inbound_message

      conversation = inbound_message.instagram_conversation
      recipient_id = conversation&.instagram_contact&.ig_scoped_user_id
      return if recipient_id.blank?

      error_message = "#{error.class}: #{error.message}"
      Rails.logger.error("process_incoming_message.failed conversation_id=#{conversation.id} inbound_message_id=#{inbound_message.id} error=#{error_message}")

      Messaging::RecordMessage.new(account: account).record_outgoing!(
        recipient_id: recipient_id,
        response_payload: {
          "message_id" => "failed-#{SecureRandom.hex(8)}",
          "error" => error_message
        },
        content: nil,
        in_reply_to_platform_message_id: inbound_message.platform_message_id,
        role: :assistant,
        status_slug: "message_failed",
        disposition_slug: Messaging::FailureDisposition.slug_for(error_message: error_message),
        llm_metadata: { "processing_error" => error_message }
      )
    rescue StandardError => record_error
      Rails.logger.error("process_incoming_message.failed_recording_error conversation_id=#{inbound_message&.instagram_conversation_id} error=#{record_error.class}: #{record_error.message}")
    end
  end
end
