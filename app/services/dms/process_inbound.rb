module Dms
  class ProcessInbound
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

      # Already saved when Meta delivers a message twice, or when this job runs again after a busy turn.
      if message_payload["mid"].present?
        inbound_message = InstagramMessage.find_by(platform_message_id: message_payload["mid"], role: :customer)
      end
      inbound_message ||= recorder.record_inbound!(webhook: incoming_webhook)
      return unless inbound_message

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
      message_id = incoming_webhook.message_payload["mid"]
      if message_id.present? && InstagramMessage.exists?(platform_message_id: message_id)
        Rails.logger.info("process_incoming_message.echo_exists webhook_id=#{incoming_webhook.id} message_id=#{incoming_webhook.platform_event_id}")
        return
      end

      message = recorder.record_echo!(webhook: incoming_webhook)
      pause_for_team!(message.instagram_conversation) if message
      Rails.logger.info("process_incoming_message.echo_recorded conversation_id=#{message&.instagram_conversation_id} message_id=#{message&.id}")
    end

    def pause_for_team!(conversation)
      contact = conversation.instagram_contact
      return if contact.personal?

      contact.update!(maybe_personal_at: Time.current) if contact.kind.nil? && conversation.only_shared_by_team?
      conversation.activate_handoff!(reason: "human_replied")
    end

    def record_processing_failure!(inbound_message:, error:)
      return unless account && inbound_message

      conversation = inbound_message.instagram_conversation

      error_message = "#{error.class}: #{error.message}"
      Rails.logger.error("process_incoming_message.failed conversation_id=#{conversation.id} inbound_message_id=#{inbound_message.id} error=#{error_message}")

      Dms::Sender.new(conversation: conversation, account: account).record_not_sent!(
        error_message: error_message,
        reply_to_platform_message_id: inbound_message.platform_message_id,
        metadata: { "processing_error" => error_message }
      )
    rescue StandardError => record_error
      Rails.logger.error("process_incoming_message.failed_recording_error conversation_id=#{inbound_message&.instagram_conversation_id} error=#{record_error.class}: #{record_error.message}")
    end
  end
end
