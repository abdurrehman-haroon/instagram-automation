module Instagram
  class ProcessIncomingCommentJob < ApplicationJob
    include RetriesThenAlerts

    queue_as :default
    sidekiq_options retry: 0

    def perform(incoming_webhook_id)
      Comments::ProcessInbound.call(incoming_webhook_id: incoming_webhook_id)
    end
  end
end
