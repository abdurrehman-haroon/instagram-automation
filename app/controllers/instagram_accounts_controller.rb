class InstagramAccountsController < ApplicationController
  def index
    @instagram_accounts = InstagramAccount.order(created_at: :desc)
  end

  def show
    @instagram_account = InstagramAccount.find(params[:id])
    @business_contexts = @instagram_account.business_contexts.order(updated_at: :desc)
    @recent_conversations = @instagram_account.instagram_conversations.includes(:instagram_contact).recent_first.limit(20)
    @recent_messages = @instagram_account.instagram_messages.includes(:instagram_contact).recent_first.limit(50)
  end
end
