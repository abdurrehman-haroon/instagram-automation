module Instagram
  class ProcessIncomingMessageJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0
    HUMAN_HANDOFF_ACKNOWLEDGEMENT = Dms::ProcessInbound::HUMAN_HANDOFF_ACKNOWLEDGEMENT

    def perform(incoming_webhook_id)
      Dms::ProcessInbound.call(incoming_webhook_id: incoming_webhook_id)
    end
  end
end
