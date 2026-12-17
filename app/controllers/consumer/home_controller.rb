module Consumer
  # The business's start page: what needs the team now.
  class HomeController < ApplicationController
    def index
      @stage_counts = Lead.open.group(:stage).count
      @ready_leads = Lead.open.where(stage: "ready").includes(:instagram_contact, :customer_items).newest_first.limit(10)
      @handoffs = InstagramConversation.with_customer.where(handoff_active: true).order(last_message_at: :desc).limit(10)
    end
  end
end
