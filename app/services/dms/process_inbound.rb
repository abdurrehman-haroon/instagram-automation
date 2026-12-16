module Dms
  class ProcessInbound
    HUMAN_HANDOFF_ACKNOWLEDGEMENT = "Thanks for reaching out. I’m forwarding this conversation to our team so a real person can help you from here. They’ll follow up as soon as possible.".freeze

    def self.call(incoming_webhook_id:)
      new(incoming_webhook_id: incoming_webhook_id).call
    end

    def initialize(incoming_webhook_id:, account: InstagramAccount.singleton, recorder: nil)
      @incoming_webhook_id = incoming_webhook_id
      @account = account
      @recorder = recorder || Dms::Recorder.new(account: account)
    end

    def call
      incoming_webhook = IncomingWebhook.find_by(id: incoming_webhook_id)
      return unless incoming_webhook&.message_event?

      message_payload = incoming_webhook.message_payload
      return if message_payload.blank?

      Rails.logger.info("process_incoming_message.start webhook_id=#{incoming_webhook.id} message_id=#{message_payload['mid']} echo=#{message_payload['is_echo']}")
      return unless account.connected?
      return if ActiveModel::Type::Boolean.new.cast(message_payload["is_deleted"])

      if ActiveModel::Type::Boolean.new.cast(message_payload["is_echo"])
        persist_echo_message!(incoming_webhook: incoming_webhook)
        return
      end

      inbound_message = find_existing_customer_message(message_payload: message_payload) ||
        recorder.record_inbound!(webhook: incoming_webhook)
      return unless inbound_message

      if human_escalation_requested?(inbound_message)
        process_human_escalation!(inbound_message: inbound_message)
        Rails.logger.info("process_incoming_message.human_escalation conversation_id=#{inbound_message.instagram_conversation_id} inbound_message_id=#{inbound_message.id}")
        return
      end

      result = Dms::ProcessAiTurn.new(
        inbound_message: inbound_message,
        account: account
      ).call

      # Another worker is answering this conversation and will pick this message up. In case that worker
      # died, look once more when its claim runs out; by then there is usually nothing left to do.
      if result.status == :busy
        claimed_until = inbound_message.instagram_conversation.reload.ai_turn_claimed_until || Time.current
        Instagram::ProcessIncomingMessageJob.set(wait_until: claimed_until + 1.second).perform_later(incoming_webhook.id)
      end

      Rails.logger.info("process_incoming_message.done conversation_id=#{inbound_message.instagram_conversation_id} inbound_message_id=#{inbound_message.id} status=#{result.status}")
    rescue MetaGraph::Error, Faraday::TooManyRequestsError
      # A rate limit is retried by the job, so it is not recorded as a failed reply.
      raise
    rescue StandardError => e
      record_processing_failure!(inbound_message: inbound_message, error: e)
      raise
    end

    private

    attr_reader :account, :incoming_webhook_id, :recorder

    # Meta echoes our own replies back too, sometimes before the AI turn that sent them has committed.
    # Waiting on the conversation lock lets that turn finish, so its reply is not mistaken for a human one.
    def persist_echo_message!(incoming_webhook:)
      recipient_id = incoming_webhook.event.dig("recipient", "id").to_s
      contact = InstagramContact.find_by(ig_scoped_user_id: recipient_id)
      lockable = contact&.instagram_conversations&.first || contact
      return record_echo_and_pause!(incoming_webhook: incoming_webhook) unless lockable

      lockable.with_lock { record_echo_and_pause!(incoming_webhook: incoming_webhook) }
    end

    def record_echo_and_pause!(incoming_webhook:)
      if find_existing_outbound_message(message_payload: incoming_webhook.message_payload)
        Rails.logger.info("process_incoming_message.echo_exists webhook_id=#{incoming_webhook.id} message_id=#{incoming_webhook.platform_event_id}")
        return
      end

      message = recorder.record_echo!(webhook: incoming_webhook)
      message&.instagram_conversation&.activate_handoff!(reason: "human_replied")
      Rails.logger.info("process_incoming_message.echo_recorded conversation_id=#{message&.instagram_conversation_id} message_id=#{message&.id}")
    end

    def human_escalation_requested?(inbound_message)
      Messaging::HumanEscalationDetector.matches?(inbound_message.content)
    end

    def process_human_escalation!(inbound_message:)
      conversation = inbound_message.instagram_conversation
      # Same lock as persist_echo_message!, so the echo of this acknowledgement waits until it is saved.
      conversation.with_lock do
        next if conversation.handoff_active?

        send_handoff_acknowledgement!(inbound_message: inbound_message, conversation: conversation)
        Handoffs::Activate.call(
          conversation: conversation,
          account: account,
          reason: "user_requested_human",
          inbound_message: inbound_message
        )
      end
    end

    def send_handoff_acknowledgement!(inbound_message:, conversation:)
      return if handoff_acknowledgement_recorded?(conversation: conversation, inbound_message: inbound_message)

      Dms::Sender.new(conversation: conversation, account: account).call(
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

    def record_processing_failure!(inbound_message:, error:)
      return unless account && inbound_message

      conversation = inbound_message.instagram_conversation
      recipient_id = conversation&.instagram_contact&.ig_scoped_user_id
      return if recipient_id.blank?

      error_message = "#{error.class}: #{error.message}"
      Rails.logger.error("process_incoming_message.failed conversation_id=#{conversation.id} inbound_message_id=#{inbound_message.id} error=#{error_message}")

      recorder.record_outbound!(
        recipient_id: recipient_id,
        response_payload: {
          "message_id" => "failed-#{inbound_message.platform_message_id || SecureRandom.hex(8)}",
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
