class InstagramConversationsController < ApplicationController
  def index
    @instagram_conversations = InstagramConversation.includes(:instagram_account, :instagram_contact).recent_first.limit(200)
  end

  def show
    @instagram_conversation = InstagramConversation.includes(:instagram_account, :instagram_contact).find(params[:id])
    @memory = @instagram_conversation.conversation_memory
    @lead = @instagram_conversation.crm_lead
    @messages = @instagram_conversation.instagram_messages.recent_first.limit(200)
  end
end
