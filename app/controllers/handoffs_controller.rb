class HandoffsController < ApplicationController
  def index
    @handoffs = InstagramConversation.with_customer.handoff_active_scope.recent_first.limit(200)
  end

  def show
    redirect_to instagram_conversation_path(params[:id])
  end
end
