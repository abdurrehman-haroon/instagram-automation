module Instagram
  class ProcessIncomingMessageJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0
    HUMAN_HANDOFF_ACKNOWLEDGEMENT = "Thanks for reaching out. I’m forwarding this conversation to our team so a real person can help you from here. They’ll follow up as soon as possible.".freeze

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

      if human_escalation_requested?(inbound_message)
        process_human_escalation!(account: account, inbound_message: inbound_message)
        Rails.logger.info("process_incoming_message.human_escalation conversation_id=#{inbound_message.instagram_conversation_id} inbound_message_id=#{inbound_message.id}")
        return
      end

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

    def human_escalation_requested?(inbound_message)
      Messaging::HumanEscalationDetector.matches?(inbound_message.content)
    end

    def process_human_escalation!(account:, inbound_message:)
      conversation = inbound_message.instagram_conversation
      return if conversation.handoff_active?

      send_handoff_acknowledgement!(account: account, inbound_message: inbound_message, conversation: conversation)
      activate_handoff!(conversation)
      deliver_handoff_email!(account: account, inbound_message: inbound_message, conversation: conversation)
    end

    def send_handoff_acknowledgement!(account:, inbound_message:, conversation:)
      return if handoff_acknowledgement_recorded?(conversation: conversation, inbound_message: inbound_message)

      Messaging::Delivery::SendReply.new(conversation: conversation, account: account).call(
        reply_text: HUMAN_HANDOFF_ACKNOWLEDGEMENT,
        metadata: { "handoff_acknowledgement" => true, "handoff_reason" => "user_requested_human" },
        reply_to_platform_message_id: inbound_message.platform_message_id
      )
    rescue StandardError => e
      Rails.logger.error("process_incoming_message.handoff_ack_failed conversation_id=#{conversation.id} error=#{e.class}: #{e.message}")
    end

    def handoff_acknowledgement_recorded?(conversation:, inbound_message:)
      conversation.instagram_messages.where(
        direction: "outbound",
        role: "assistant",
        in_reply_to_platform_message_id: inbound_message.platform_message_id,
        content: HUMAN_HANDOFF_ACKNOWLEDGEMENT
      ).exists?
    end

    def activate_handoff!(conversation)
      attrs = { handoff_active: true, ai_batch_until: nil }
      attrs[:handoff_at] = Time.current if conversation.handoff_at.blank?

      closed_status = InstagramConversation.statuses.find_by(slug: "closed")
      if closed_status
        attrs[:status] = closed_status
        attrs[:disposition] = closed_status.dispositions.active.find_by(slug: "resolved")
      end

      conversation.update!(attrs)
    end

    def deliver_handoff_email!(account:, inbound_message:, conversation:)
      return if account.email.blank?

      HandoffMailer.with(
        conversation: conversation,
        summary: handoff_summary(conversation: conversation, inbound_message: inbound_message),
        recipient: account.email
      ).buyer_handoff.deliver_now
    rescue StandardError => e
      Rails.logger.error("process_incoming_message.handoff_email_failed conversation_id=#{conversation.id} error=#{e.class}: #{e.message}")
    end

    def handoff_summary(conversation:, inbound_message:)
      contact = conversation.instagram_contact
      {
        "customer" => {
          "display_name" => contact&.display_name,
          "username" => contact&.username,
          "ig_scoped_user_id" => contact&.ig_scoped_user_id
        }.compact,
        "conversation" => { "id" => conversation.id },
        "product" => "Not identified",
        "handoff_reason" => "Customer asked to speak with a human.",
        "latest_customer_message" => inbound_message.summary,
        "collected_info" => {
          "phone" => contact&.phone_number,
          "city" => contact&.city
        }.compact,
        "missing_info" => [],
        "recent_messages" => conversation.instagram_messages.recent_first.limit(5).map do |message|
          {
            "role" => message.role,
            "direction" => message.direction,
            "summary" => message.summary,
            "timestamp" => message.timestamp
          }.compact
        end.reverse
      }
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
