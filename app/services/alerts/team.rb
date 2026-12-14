module Alerts
  # Emails the team about problems the bot cannot fix, without flooding them during an outage.
  class Team
    CONVERSATION_INTERVAL = 1.hour
    CONNECTION_INTERVAL = 24.hours

    def initialize(account: InstagramAccount.singleton)
      @account = account
    end

    def processing_failed(error:, conversation: nil)
      return connection_lost(error.message) if error.is_a?(MetaGraph::Error) && error.token?

      alert_about(conversation) do |mailer|
        mailer.with(conversation: conversation, recipient: recipient, error_message: error.message).reply_failed
      end
    end

    def customer_waiting(conversation:)
      alert_about(conversation) do |mailer|
        mailer.with(conversation: conversation, recipient: recipient).customer_waiting
      end
    end

    # Also shows a banner in the dashboard until Instagram is reconnected or works again.
    def connection_lost(reason)
      return unless account.persisted?

      account.update_columns(connection_error: reason.to_s.truncate(250))
      alert_about_connection("Instagram has stopped accepting the app's access: #{reason}")
    end

    def connection_expiring(expires_at)
      alert_about_connection("The Instagram connection expires on #{expires_at.to_fs(:long)}.")
    end

    private

    attr_reader :account

    def recipient
      account.handoff_email
    end

    def alert_about(conversation)
      return if conversation.nil? || recipient.blank?
      return if conversation.team_alerted_at&.after?(CONVERSATION_INTERVAL.ago)

      yield(TeamAlertMailer).deliver_later
      conversation.update_columns(team_alerted_at: Time.current)
    end

    def alert_about_connection(problem)
      return if recipient.blank?
      return if account.connection_alerted_at&.after?(CONNECTION_INTERVAL.ago)

      TeamAlertMailer.with(recipient: recipient, problem: problem).connection_problem.deliver_later
      account.update_columns(connection_alerted_at: Time.current)
    end
  end
end
