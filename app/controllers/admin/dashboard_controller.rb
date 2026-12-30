module Admin
  # The admin start page: is the bot working, what happened today, and what needs a person.
  class DashboardController < BaseController
    def index
      @account = InstagramAccount.singleton
      @sending = DmSetting.current.send_replies?
      @latest_webhook_at = IncomingWebhook.maximum(:received_at)
      @failed_replies = InstagramMessage.outbound_scope.failed.since(24.hours.ago).count

      today = Time.zone.now.beginning_of_day
      messages = InstagramMessage.from_shoppers.since(today)
      @today = {
        new_chats: InstagramConversation.from_shoppers.where(created_at: today..).count,
        customer_messages: messages.inbound_scope.customer_scope.count,
        bot_replies: messages.outbound_scope.assistant_scope.not_failed.count,
        team_replies: messages.outbound_scope.where(role: "human").count,
        comments: InstagramComment.by_role("customer").where(created_at: today..).count
      }

      @funnel = Leads::Funnel.new(days: params[:days])
      @stage_counts = Lead.from_shoppers.open.group(:stage).count
      @ready_leads = Lead.from_shoppers.open.where(stage: "ready").includes(:instagram_contact, :customer_items).order(ready_at: :desc).limit(8)
      @handoffs = InstagramConversation.from_shoppers.with_customer.handoff_active_scope.recent_first.limit(8)

      @recent_conversations = InstagramConversation.with_customer.includes(:leads).recent_first.limit(10)
      @latest_messages = InstagramMessage.latest_by_conversation((@handoffs + @recent_conversations).map(&:id))
    end
  end
end
