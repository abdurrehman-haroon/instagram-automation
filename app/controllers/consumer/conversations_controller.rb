module Consumer
  # Read a chat, take it over from the bot and hand it back, and correct what the AI remembers.
  class ConversationsController < ApplicationController
    before_action :set_conversation, only: %i[show take_over hand_back end_visit mark_personal mark_test mark_customer update_summary]

    def index
      @conversations = InstagramConversation.with_customer.order(last_message_at: :desc)
      @conversations = if params[:personal] == "1"
        @conversations.where(instagram_contact_id: InstagramContact.personal.or(InstagramContact.maybe_personal).select(:id))
      elsif params[:test] == "1"
        @conversations.where(instagram_contact_id: InstagramContact.test.select(:id))
      else
        @conversations.from_shoppers
      end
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

    # Asked from the chat, Home and the admin pages, so each goes back to where it was.
    def mark_personal
      @conversation.instagram_contact.mark_personal!
      redirect_back_or_to conversation_path(@conversation), notice: "Marked as personal. The bot won't write in this chat, and it isn't counted."
    end

    def mark_test
      @conversation.instagram_contact.mark_test!
      redirect_back_or_to conversation_path(@conversation), notice: "Marked as a test. The bot still answers, and the chat isn't counted."
    end

    def mark_customer
      @conversation.instagram_contact.mark_customer!
      redirect_back_or_to conversation_path(@conversation), notice: "Marked as a customer. The bot answers their next message."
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
