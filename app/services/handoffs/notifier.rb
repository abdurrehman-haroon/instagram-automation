module Handoffs
  class Notifier
    def initialize(account:)
      @account = account
    end

    def buyer(conversation:, summary:)
      return false if account.handoff_email.blank?

      mail = HandoffMailer.with(
        conversation: conversation,
        summary: summary,
        recipient: account.handoff_email
      ).buyer_handoff
      # The conversation is locked here, so the mail server must not be waited on until it is released.
      ActiveRecord.after_all_transactions_commit { mail.deliver_later }
      true
    rescue StandardError => e
      Rails.logger.error("handoffs.notifier.buyer_failed conversation_id=#{conversation.id} error=#{e.class}: #{e.message}")
      false
    end

    def comment(comment:, summary:)
      return false if account.handoff_email.blank?
      return false if comment.handoff_email_sent?

      HandoffMailer.with(
        comment: comment,
        summary: summary,
        recipient: account.handoff_email
      ).comment_handoff.deliver_now
      comment.mark_handoff_email_sent!
      true
    rescue StandardError => e
      Rails.logger.error("handoffs.notifier.comment_failed comment_id=#{comment.comment_id} error=#{e.class}: #{e.message}")
      false
    end

    private

    attr_reader :account
  end
end
