module Consumer
  # Read a chat, take it over from the bot and hand it back, and correct what the AI remembers.
  class ConversationsController < ApplicationController
    before_action :set_conversation, only: %i[show take_over hand_back end_visit update_summary]

    def index
      @conversations = InstagramConversation.with_customer.order(last_message_at: :desc)
      @conversations = @conversations.where(handoff_active: true) if params[:handoff] == "1"
      if params[:q].present?
        query = "%#{params[:q].strip}%"
        @conversations = @conversations.joins(:instagram_contact)
          .where("instagram_contacts.name ILIKE :q OR instagram_contacts.username ILIKE :q OR instagram_contacts.phone_number ILIKE :q OR instagram_contacts.city ILIKE :q", q: query)
      end
      @conversations = @conversations.limit(200)
    end

    def show
      @messages = @conversation.instagram_messages.with_attached_photos.with_attached_recording.with_attached_shared_files.recent_first.limit(200).reverse
      @lead = @conversation.open_lead
      @past_leads = @conversation.leads.closed.includes(:customer_items).order(created_at: :desc).limit(10)
    end

    def take_over
      @conversation.activate_handoff!
      redirect_to conversation_path(@conversation), notice: "You have the chat. The bot stays quiet."
    end

    def hand_back
      @conversation.resolve_handoff!
      redirect_to conversation_path(@conversation), notice: "The bot answers new messages again."
    end

    def end_visit
      @conversation.reset_handoff_state!
      redirect_to conversation_path(@conversation), notice: "Visit ended. The customer's next message opens a new lead."
    end

    def update_summary
      summary = params.dig(:instagram_conversation, :summary).to_s.strip.presence
      @conversation.update!(summary: summary, summary_updated_at: Time.current)
      redirect_to conversation_path(@conversation), notice: summary ? "Summary saved." : "Summary cleared."
    end

    private

    def set_conversation
      @conversation = InstagramConversation.with_customer.find(params[:id])
    end
  end
end
