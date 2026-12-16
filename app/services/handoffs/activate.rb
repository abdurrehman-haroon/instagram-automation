module Handoffs
  class Activate
    def self.call(...)
      new(...).call
    end

    def initialize(conversation:, account:, reason:, batch: nil, inbound_message: nil, notify: true)
      @conversation = conversation
      @account = account
      @reason = reason
      @batch = batch
      @inbound_message = inbound_message
      @notify = notify
    end

    def call
      return false if conversation.handoff_active?

      conversation.activate_handoff!(reason: reason)
      notifier.buyer(conversation: conversation, summary: summary) if notify
      true
    end

    private

    attr_reader :account, :batch, :conversation, :inbound_message, :notify, :reason

    def summary
      @summary ||= SummaryBuilder.new(
        conversation: conversation,
        batch: batch,
        inbound_message: inbound_message,
        reason: reason
      ).call
    end

    def notifier
      @notifier ||= Notifier.new(account: account)
    end
  end
end
