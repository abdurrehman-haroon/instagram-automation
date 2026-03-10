class InstagramAccountsController < ApplicationController
  def index
    @instagram_accounts = InstagramAccount.order(created_at: :desc)
  end

  def show
    @instagram_account = InstagramAccount.find(params[:id])
    @recent_conversations = InstagramConversation.includes(:instagram_contact, :status, :disposition).recent_first.limit(20)
    @recent_messages = InstagramMessage.includes(:instagram_contact).recent_first.limit(50)
  end
end
