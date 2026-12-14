module Instagram
  class ProcessIncomingMessageJob < ApplicationJob
    include RetriesThenAlerts

    queue_as :default
    sidekiq_options retry: 0
    HUMAN_HANDOFF_ACKNOWLEDGEMENT = Dms::ProcessInbound::HUMAN_HANDOFF_ACKNOWLEDGEMENT

    def perform(incoming_webhook_id)
      Dms::ProcessInbound.call(incoming_webhook_id: incoming_webhook_id)
    end

    private

    def failed_conversation
      mid = IncomingWebhook.find_by(id: arguments.first)&.platform_event_id
      InstagramMessage.find_by(platform_message_id: mid)&.instagram_conversation if mid.present?
    end
  end
end
