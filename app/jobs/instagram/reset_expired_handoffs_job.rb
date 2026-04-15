module Instagram
  class ResetExpiredHandoffsJob < ApplicationJob
    queue_as :default

    def perform(force: false)
      business_content = InstagramAccount.singleton.business_content || InstagramAccountBusinessContent.new(
        instagram_account: InstagramAccount.singleton
      )

      reset_count = 0

      InstagramConversation.where(handoff_active: true).find_each do |conversation|
        did_reset = if force
          conversation.reset_handoff_state!
          true
        else
          conversation.clear_handoff_if_expired!(business_content: business_content)
        end

        reset_count += 1 if did_reset
      end

      Rails.logger.info("instagram.reset_expired_handoffs completed force=#{force} reset_count=#{reset_count}")
    end
  end
end
