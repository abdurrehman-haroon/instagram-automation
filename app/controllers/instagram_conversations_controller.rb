class InstagramConversationsController < ApplicationController
  def index
    @instagram_conversations = InstagramConversation.includes(:instagram_contact, :status, :disposition).recent_first.limit(200)
  end

  def show
    @instagram_conversation = instagram_conversation
    @messages = @instagram_conversation.instagram_messages.recent_first.limit(200)
    @status_transitions = @instagram_conversation.status_transitions.includes(:from_status, :to_status, :from_disposition, :to_disposition).order(created_at: :desc).limit(100)
  end

  def reset
    instagram_conversation.reset_handoff_state!
    redirect_to instagram_conversation_path(instagram_conversation), notice: "Conversation AI state was reset."
  end

  private

  def instagram_conversation
    @instagram_conversation ||= InstagramConversation.includes(:instagram_contact, :status, :disposition).find(params[:id])
  end
end
