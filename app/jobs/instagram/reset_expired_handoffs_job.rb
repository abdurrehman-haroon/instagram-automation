module Instagram
  class ResetExpiredHandoffsJob < ApplicationJob
    queue_as :default

    def perform(force: false)
      business_content = InstagramAccount.singleton.business_content || InstagramAccountBusinessContent.new(
        instagram_account: InstagramAccount.singleton
      )

      reset_count = 0

      InstagramConversation.where(handoff_active: true).find_each do |conversation|
        unanswered = []
        person_needed = false

        # Lock and reload, so a human reply arriving right now still extends the pause.
        did_reset = conversation.with_lock do
          if force
            conversation.reset_handoff_state!
            true
          else
            unanswered = conversation.unanswered_customer_messages
            person_needed = conversation.awaiting_requested_person? && recent?(conversation, business_content)
            conversation.clear_handoff_if_expired!(business_content: business_content)
          end
        end
        next unless did_reset

        reset_count += 1
        # The webhook job of their last message answers everything they sent while paused.
        last_message = unanswered.last
        ProcessIncomingMessageJob.perform_later(last_message.incoming_webhook_id) if last_message&.incoming_webhook_id
        Alerts::Team.new.customer_waiting(conversation: conversation) if unanswered.any? || person_needed
      end

      Rails.logger.info("instagram.reset_expired_handoffs completed force=#{force} reset_count=#{reset_count}")
    end

    private

    # Avoids a burst of emails about long-forgotten handoffs.
    def recent?(conversation, business_content)
      conversation.handoff_at > (business_content.cool_off_period_hours.hours + 1.day).ago
    end
  end
end
