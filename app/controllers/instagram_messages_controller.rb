class InstagramMessagesController < ApplicationController
  def index
    @instagram_messages = InstagramMessage.includes(:instagram_contact, :instagram_conversation, :status, :disposition).recent_first.limit(300)
  end

  def show
    @instagram_message = InstagramMessage.includes(:instagram_contact, :instagram_conversation, :incoming_webhook, :status, :disposition).find(params[:id])
  end
end
