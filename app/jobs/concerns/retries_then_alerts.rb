# Retries temporary problems for about two minutes, then emails the team.
# Including jobs implement failed_conversation.
module RetriesThenAlerts
  extend ActiveSupport::Concern

  ATTEMPTS = 4

  included do
    # Later handlers win. Anything Meta rejected for good goes straight to the team.
    retry_on(StandardError, wait: :polynomially_longer, attempts: ATTEMPTS) { |job, error| job.alert_team(error) }
    discard_on(MetaGraph::Error) { |job, error| job.alert_team(error) }
    retry_on(MetaGraph::TransientError, wait: :polynomially_longer, attempts: ATTEMPTS) { |job, error| job.alert_team(error) }
  end

  def alert_team(error)
    Rails.logger.error("#{self.class.name}.gave_up arguments=#{arguments.inspect} error=#{error.class}: #{error.message}")
    Alerts::Team.new.processing_failed(error: error, conversation: failed_conversation)
  end

  private

  def failed_conversation
    nil
  end
end
