module Consumer
  # The business's start page: what needs the team now, and how today is going.
  class HomeController < ApplicationController
    def index
      @sending = DmSetting.current.send_replies?
      @funnel = Leads::Funnel.new(days: params[:days])
      @stage_counts = Lead.from_shoppers.open.group(:stage).count
      @ready_leads = Lead.from_shoppers.open.where(stage: "ready").includes(:instagram_contact, :customer_items).order(ready_at: :desc).limit(10)
      @handoffs = InstagramConversation.from_shoppers.with_customer.handoff_active_scope.recent_first.limit(10)
      # Every chat the team has, not only the ones listed, for the counts. There are only ever a few.
      @latest_messages = InstagramMessage.latest_by_conversation(InstagramConversation.from_shoppers.handoff_active_scope.select(:id))
      @handoff_count = InstagramConversation.from_shoppers.handoff_active_scope.count
      @waiting = @latest_messages.values.count(&:inbound?)

      @maybe_personal = InstagramConversation.with_customer.where(instagram_contact_id: InstagramContact.maybe_personal.select(:id)).recent_first.limit(10)

      today = Time.zone.now.beginning_of_day
      @today = {
        new_chats: InstagramConversation.from_shoppers.where(created_at: today..).count,
        customer_messages: InstagramMessage.from_shoppers.since(today).inbound_scope.customer_scope.count
      }
    end
  end
end
