module Instagram
  class LeadAlertJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0
    retry_on StandardError, wait: :polynomially_longer, attempts: 5

    def perform(conversation_id, level)
      conversation = InstagramConversation.find_by(id: conversation_id)
      recipient = InstagramAccount.singleton.handoff_email
      return if conversation.nil? || recipient.blank?

      TeamAlertMailer.with(conversation: conversation, recipient: recipient, level: level).new_lead.deliver_now
    end
  end
end
