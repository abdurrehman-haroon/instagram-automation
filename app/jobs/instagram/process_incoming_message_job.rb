module Instagram
  class ProcessIncomingMessageJob < ApplicationJob
    include RetriesThenAlerts

    queue_as :default
    sidekiq_options retry: 0
    HUMAN_HANDOFF_ACKNOWLEDGEMENT = Dms::ProcessInbound::HUMAN_HANDOFF_ACKNOWLEDGEMENT
    RATE_LIMIT_ATTEMPTS = 20
    # Longer than this, the daily limit is used up: a person should answer instead.
    LONGEST_RATE_LIMIT_WAIT = 5.minutes

    # When many DMs arrive at once, wait as long as the AI provider asks instead of emailing the team.
    rescue_from(Faraday::TooManyRequestsError) do |error|
      next alert_team(error) if executions >= RATE_LIMIT_ATTEMPTS

      seconds = error.response&.dig(:headers, "retry-after").to_i
      next alert_team(error) if seconds.seconds > LONGEST_RATE_LIMIT_WAIT

      retry_job(wait: (seconds.positive? ? seconds : 30).seconds)
    end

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
