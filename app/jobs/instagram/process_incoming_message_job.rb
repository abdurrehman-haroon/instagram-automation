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
        inbound_message = account.instagram_messages.find_by(external_message_id: message_payload["mid"], role: "customer")
      end

      if inbound_message.present?
        if account.instagram_messages.exists?(role: "assistant", reply_to_platform_message_id: inbound_message.external_message_id)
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
      memory = conversation.conversation_memory || conversation.build_conversation_memory

      routing_result = Conversations::IntentRouter.new(
        message_text: inbound_message.content,
        conversation: conversation
      ).call
      Rails.logger.info("process_incoming_message.routing conversation_id=#{conversation.id} intent=#{routing_result['intent']} score_delta=#{routing_result['intent_score_delta']}")

      if routing_result["intent"] == "spam"
        Conversations::StateUpdater.new(
          conversation: conversation,
          memory: memory,
          inbound_message: inbound_message,
          routing_result: routing_result,
          llm_result: {
            "state_updates" => {},
            "objection" => nil,
            "next_best_action" => "ignore_spam"
          },
          escalation_result: {
            "should_escalate" => false,
            "reason" => nil,
            "handoff_payload" => nil
          }
        ).call
        Rails.logger.info("process_incoming_message.spam_skipped conversation_id=#{conversation.id}")
        return
      end

      business_context = BusinessContext.for(
        page_account_id: conversation.page_account_id,
        instagram_account: account
      )

      llm_result = Llm::ComposeReply.new(
        conversation: conversation,
        memory: memory,
        business_context: business_context,
        routing_result: routing_result,
        inbound_message: inbound_message
      ).call

      # Escalation is disabled: always keep automated LLM reply path.
      escalation_result = {
        "should_escalate" => false,
        "reason" => nil,
        "handoff_payload" => nil
      }

      Conversations::StateUpdater.new(
        conversation: conversation,
        memory: memory,
        inbound_message: inbound_message,
        routing_result: routing_result,
        llm_result: llm_result,
        escalation_result: escalation_result
      ).call

      Crm::CreateOrUpdateLead.new(
        conversation: conversation,
        memory: memory,
        llm_result: llm_result,
        escalation_result: escalation_result
      ).call

      reply_text = llm_result["reply_text"]

      reply_text = Conversations::ReplyGuardrails.new(
        reply_text: reply_text,
        business_context: business_context
      ).call

      if send_replies_enabled?
        begin
          Instagram::SendReply.new(conversation: conversation).call(
            reply_text: reply_text,
            metadata: llm_result["llm_metadata"] || {},
            reply_to_external_message_id: inbound_message.external_message_id
          )
        rescue MetaGraph::Error => e
          Rails.logger.error("process_incoming_message.send_failed conversation_id=#{conversation.id} error=#{e.message}")
          Instagram::MessageRecorder.new(account: account).record_outgoing!(
            recipient_id: conversation.instagram_user_id,
            response_payload: {
              "message_id" => "failed-#{SecureRandom.hex(8)}",
              "error" => e.message
            },
            text: reply_text,
            reply_to_platform_message_id: inbound_message.external_message_id,
            role: "assistant",
            status: "failed",
            llm_metadata: (llm_result["llm_metadata"] || {}).merge("send_error" => e.message)
          )
        end
      else
        Instagram::MessageRecorder.new(account: account).record_outgoing!(
          recipient_id: conversation.instagram_user_id,
          response_payload: {
            "message_id" => "dryrun-#{SecureRandom.hex(8)}"
          },
          text: reply_text,
          reply_to_platform_message_id: inbound_message.external_message_id,
          role: "assistant",
          status: "draft",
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
  end
end
