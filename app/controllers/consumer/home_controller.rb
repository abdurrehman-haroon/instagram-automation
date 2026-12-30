module Consumer
  # The business's start page: what needs the team now, and how today is going.
  class HomeController < ApplicationController
    def index
      @sending = DmSetting.current.send_replies?
      @funnel = Leads::Funnel.new(days: params[:days])
      @stage_counts = Lead.open.group(:stage).count
      @ready_leads = Lead.open.where(stage: "ready").includes(:instagram_contact, :customer_items).order(ready_at: :desc).limit(10)
      @handoffs = InstagramConversation.with_customer.handoff_active_scope.recent_first.limit(10)
      # Every chat the team has, not only the ones listed, for the counts. There are only ever a few.
      @latest_messages = InstagramMessage.latest_by_conversation(InstagramConversation.handoff_active_scope.select(:id))
      @handoff_count = InstagramConversation.handoff_active_scope.count
      @waiting = @latest_messages.values.count(&:inbound?)

      today = Time.zone.now.beginning_of_day
      @today = {
        new_chats: InstagramConversation.where(created_at: today..).count,
        customer_messages: InstagramMessage.since(today).inbound_scope.customer_scope.count
      }
    end
  end
end
