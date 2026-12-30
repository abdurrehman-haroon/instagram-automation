module Admin
  class InstagramConversationsController < BaseController
    before_action :set_instagram_conversation, only: %i[show reset update_status activate_handoff resolve_handoff update_contact update_summary]

    def index
      @statuses = InstagramConversation.all_statuses
      @dispositions = InstagramConversation.all_dispositions

      @instagram_conversations = InstagramConversation.with_customer
      @instagram_conversations = apply_filters(@instagram_conversations)
      @instagram_conversations = @instagram_conversations.recent_first.limit(200)
    end

    def show
      @lead = @instagram_conversation.open_lead || @instagram_conversation.leads.newest_first.first
      @past_leads = @instagram_conversation.leads.closed.where.not(id: @lead&.id).includes(:customer_items).order(created_at: :desc).limit(10)
      @comments = InstagramComment.where(instagram_contact: @instagram_conversation.instagram_contact).recent_first.limit(10)
      @messages = @instagram_conversation.instagram_messages.includes(:status, :disposition, :external_logs).with_attached_photos.with_attached_recording.with_attached_shared_files.recent_first.limit(300).reverse
      @status_transitions = @instagram_conversation.status_transitions.includes(:from_status, :to_status, :from_disposition, :to_disposition).order(created_at: :desc).limit(100)
      @statuses = InstagramConversation.all_statuses
      @dispositions = InstagramConversation.all_dispositions.where(status_id: @instagram_conversation.status_id)
    end

    def reset
      @instagram_conversation.reset_handoff_state!
      redirect_to admin_instagram_conversation_path(@instagram_conversation), notice: "Visit ended. The customer's next message opens a new lead."
    end

    def update_status
      status = InstagramConversation.statuses.find(params[:status_id])
      disposition = params[:disposition_id].present? ? Disposition.find_by(id: params[:disposition_id], status_id: status.id) : nil

      @instagram_conversation.assign_attributes(status: status, disposition: disposition)
      if @instagram_conversation.save
        last_transition = @instagram_conversation.status_transitions.order(:created_at).last
        if params[:notes].present? && last_transition.present?
          last_transition.update(notes: params[:notes])
        end
        redirect_to admin_instagram_conversation_path(@instagram_conversation), notice: "Conversation status updated."
      else
        redirect_to admin_instagram_conversation_path(@instagram_conversation), alert: @instagram_conversation.errors.full_messages.to_sentence
      end
    end

    def activate_handoff
      if @instagram_conversation.activate_handoff!
        redirect_to admin_instagram_conversation_path(@instagram_conversation), notice: "Handoff activated."
      else
        redirect_to admin_instagram_conversation_path(@instagram_conversation), alert: @instagram_conversation.errors.full_messages.to_sentence
      end
    end

    def resolve_handoff
      if @instagram_conversation.resolve_handoff!
        redirect_to admin_instagram_conversation_path(@instagram_conversation), notice: "Handoff resolved."
      else
        redirect_to admin_instagram_conversation_path(@instagram_conversation), alert: @instagram_conversation.errors.full_messages.to_sentence
      end
    end

    def update_contact
      contact = @instagram_conversation.instagram_contact
      if contact.save_from_team(contact_params)
        redirect_to admin_instagram_conversation_path(@instagram_conversation), notice: "Customer details updated."
      else
        redirect_to admin_instagram_conversation_path(@instagram_conversation), alert: contact.errors.full_messages.to_sentence
      end
    end

    # The team can correct the summary; the AI carries on from what they wrote.
    def update_summary
      summary = params.dig(:instagram_conversation, :summary).to_s.strip.presence
      @instagram_conversation.update!(summary: summary, summary_updated_at: Time.current)
      redirect_to admin_instagram_conversation_path(@instagram_conversation), notice: summary ? "Summary saved." : "Summary cleared."
    end

    private

    def set_instagram_conversation
      @instagram_conversation = InstagramConversation.with_customer.find(params[:id])
    end

    def apply_filters(scope)
      filtered = scope
      if params[:q].present?
        query = "%#{params[:q].strip}%"
        filtered = filtered.joins(:instagram_contact).where(
          "instagram_contacts.name ILIKE :q OR instagram_contacts.username ILIKE :q OR instagram_contacts.phone_number ILIKE :q OR instagram_contacts.city ILIKE :q OR instagram_contacts.ig_scoped_user_id ILIKE :q",
          q: query
        )
      end

      filtered = filtered.where(status_id: params[:status_id]) if params[:status_id].present?
      filtered = filtered.where(disposition_id: params[:disposition_id]) if params[:disposition_id].present?
      filtered = filtered.where(handoff_active: ActiveModel::Type::Boolean.new.cast(params[:handoff_active])) if params[:handoff_active].present?
      if params[:message_type].presence_in(InstagramMessage::MESSAGE_TYPES)
        filtered = filtered.where(id: InstagramMessage.where(message_type: params[:message_type]).select(:instagram_conversation_id))
      end
      filtered = filtered.missing_phone if params[:missing_phone] == "1"
      filtered = filtered.missing_city if params[:missing_city] == "1"
      filtered = filtered.recent if params[:recent] == "1"
      filtered
    end

    def contact_params
      params.require(:instagram_contact).permit(:name, :phone_number, :city, :address, :language)
    end
  end
end
