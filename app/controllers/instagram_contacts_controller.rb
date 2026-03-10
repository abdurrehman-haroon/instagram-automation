class InstagramContactsController < ApplicationController
  def index
    @instagram_contacts = InstagramContact.includes(:instagram_account).recent_first.limit(200)
  end

  def show
    @instagram_contact = InstagramContact.find(params[:id])
    @conversations = @instagram_contact.instagram_conversations.includes(:instagram_account).recent_first
    @messages = @instagram_contact.instagram_messages.recent_first.limit(100)
  end
end
