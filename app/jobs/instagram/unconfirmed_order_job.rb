module Instagram
  # A customer who gave everything but never said whether the order is right: the team gets it anyway, marked as not
  # confirmed. The bot keeps answering, so a late "yes" still confirms it. Booked by Dms::ProcessAiTurn.
  class UnconfirmedOrderJob < ApplicationJob
    queue_as :default

    WAIT = 30.minutes
    REASON = "order_not_confirmed".freeze

    # reply_id is the bot reply this comes after. A newer one booked its own job.
    def perform(lead_id, reply_id)
      lead = Lead.find_by(id: lead_id)
      return if lead.nil?

      conversation = lead.instagram_conversation
      conversation.with_lock do
        lead.reload
        next if !lead.open? || lead.emailed_at || lead.order_confirmed_at || conversation.handoff_active?
        next if conversation.instagram_contact.personal?
        next if lead.customer_items.none?(&:wants?)
        next if conversation.instagram_messages.outbound_scope.assistant_scope.not_failed.maximum(:id) != reply_id

        lead.raise_stage!("ready")
        lead.update!(emailed_at: Time.current)
        summary = Handoffs::SummaryBuilder.new(conversation: conversation, inbound_message: conversation.latest_customer_message, reason: REASON).call
        Handoffs::Notifier.new(account: InstagramAccount.singleton).buyer(conversation: conversation, summary: summary)
      end
    end
  end
end
