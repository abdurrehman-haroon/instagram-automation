class InstagramMessagesController < ApplicationController
  def index
    @instagram_messages = InstagramMessage.includes(:instagram_account, :instagram_contact, :instagram_conversation).recent_first.limit(300)
  end

  def show
    @instagram_message = InstagramMessage.includes(:instagram_account, :instagram_contact, :instagram_conversation, :incoming_webhook).find(params[:id])
  end
end
