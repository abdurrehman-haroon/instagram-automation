module Conversations
  class ActivateHandoff
    FINAL_HANDOFF_MESSAGE = "Thanks for the details. A human assistant will continue with you shortly and confirm the next steps."

    def initialize(conversation:, account:, inbound_batch:, llm_result:, eligibility:)
      @conversation = conversation
      @account = account
      @inbound_batch = inbound_batch
      @llm_result = llm_result
      @eligibility = eligibility
    end

    def call
      ensure_handoff_state!
      ensure_final_message!
      ensure_notification_email!
      conversation.reload
    end

    private

    attr_reader :account, :conversation, :eligibility, :inbound_batch, :llm_result

    def ensure_handoff_state!
      summary = Conversations::HandoffSummaryBuilder.new(
        conversation: conversation,
        account: account,
        inbound_batch: inbound_batch,
        llm_result: llm_result,
        eligibility: eligibility
      ).call

      closed_status = InstagramConversation.status_by_slug!("closed")
      resolved_disposition = closed_status.dispositions.active.find_by!(slug: "resolved")
      handoff_time = conversation.handoff_at || Time.current

      conversation.update!(
        handoff_active: true,
        handoff_at: handoff_time,
        handoff_summary: merged_handoff_summary(summary),
        status: closed_status,
        disposition: resolved_disposition,
        last_message_at: [conversation.last_message_at, handoff_time].compact.max
      )
    end

    def ensure_final_message!
      return if side_effects["final_message_sent_at"].present?

      metadata = {
        "handoff_final_message" => true,
        "handoff_at" => conversation.handoff_at&.iso8601,
        "eligibility_checks" => eligibility["checks"] || {}
      }

      message = if send_replies_enabled?
        Instagram::Delivery::SendReply.new(conversation: conversation, account: account).call(
          reply_text: FINAL_HANDOFF_MESSAGE,
          metadata: metadata,
          reply_to_platform_message_id: inbound_batch.latest_message&.platform_message_id
        )
      else
        Instagram::Recorders::MessageRecorder.new(account: account).record_outgoing!(
          recipient_id: conversation.instagram_contact&.ig_scoped_user_id,
          response_payload: { "message_id" => "handoff-dryrun-#{SecureRandom.hex(8)}" },
          content: FINAL_HANDOFF_MESSAGE,
          in_reply_to_platform_message_id: inbound_batch.latest_message&.platform_message_id,
          role: :assistant,
          status_slug: "message_draft",
          llm_metadata: metadata.merge("send_skipped" => true)
        )
      end

      update_side_effects!(
        "final_message_sent_at" => Time.current.iso8601,
        "final_message_id" => message.platform_message_id
      )
    rescue StandardError => e
      Rails.logger.error("activate_handoff.final_message_failed conversation_id=#{conversation.id} error=#{e.message}")
      update_side_effects!("final_message_error" => e.message)
    end

    def ensure_notification_email!
      return if side_effects["notification_sent_at"].present?
      return if account.email.blank?

      HandoffMailer.with(
        conversation: conversation,
        summary: conversation.handoff_summary,
        recipient: account.email
      ).buyer_handoff.deliver_now

      update_side_effects!("notification_sent_at" => Time.current.iso8601)
    rescue StandardError => e
      Rails.logger.error("activate_handoff.notification_failed conversation_id=#{conversation.id} error=#{e.message}")
      update_side_effects!("notification_error" => e.message)
    end

    def merged_handoff_summary(summary)
      existing = conversation.handoff_summary.deep_stringify_keys
      existing.deep_merge(summary.deep_stringify_keys).tap do |payload|
        payload["side_effects"] ||= {}
      end
    end

    def update_side_effects!(attributes)
      payload = conversation.reload.handoff_summary.deep_stringify_keys
      payload["side_effects"] ||= {}
      payload["side_effects"].merge!(attributes.stringify_keys)
      conversation.update!(handoff_summary: payload)
    end

    def side_effects
      conversation.handoff_summary.fetch("side_effects", {})
    end

    def send_replies_enabled?
      ActiveModel::Type::Boolean.new.cast(
        ENV.fetch("INSTAGRAM_SEND_REPLIES", "true")
      )
    end
  end
end
