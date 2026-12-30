module Admin
  class HandoffsController < BaseController
    def index
      @handoffs = InstagramConversation.from_shoppers.with_customer.handoff_active_scope.recent_first.limit(200)
    end

    def show
      redirect_to admin_instagram_conversation_path(params[:id])
    end
  end
end
