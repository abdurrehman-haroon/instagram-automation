module Admin
  class LeadsController < BaseController
    before_action :set_lead, only: %i[show edit update destroy close reopen]

    def index
      @leads = Lead.includes(:customer_items, instagram_contact: [], instagram_conversation: []).newest_first
      @leads = @leads.where(stage: params[:stage]) if params[:stage].presence_in(Lead::STAGES)
      @leads = @leads.open if params[:state] == "open"
      @leads = @leads.closed if params[:state] == "closed"
      if params[:q].present?
        query = "%#{params[:q].strip}%"
        @leads = @leads.joins(:instagram_contact).where(
          "instagram_contacts.name ILIKE :q OR instagram_contacts.username ILIKE :q OR instagram_contacts.phone_number ILIKE :q OR instagram_contacts.city ILIKE :q",
          q: query
        )
      end
      @leads = @leads.limit(200)
    end

    def show
      @conversation = @lead.instagram_conversation
      @contact = @lead.instagram_contact
    end

    def new
      @lead = Lead.new(instagram_conversation_id: params[:instagram_conversation_id])
    end

    def create
      conversation = InstagramConversation.find_by(id: lead_params[:instagram_conversation_id])
      @lead = Lead.new(lead_params.except(:closed).merge(instagram_conversation: conversation, instagram_contact: conversation&.instagram_contact))
      if @lead.save
        redirect_to admin_lead_path(@lead), notice: "Lead created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      attrs = lead_params.except(:instagram_conversation_id, :closed)
      if lead_params.key?(:closed)
        closed = ActiveModel::Type::Boolean.new.cast(lead_params[:closed])
        attrs[:closed_at] = closed ? (@lead.closed_at || Time.current) : nil
      end
      if @lead.update(attrs)
        redirect_to admin_lead_path(@lead), notice: "Lead saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @lead.destroy!
      redirect_to admin_leads_path, notice: "Lead deleted. Its items were kept on the customer."
    end

    def close
      @lead.close!
      redirect_to admin_lead_path(@lead), notice: "Lead closed. The customer's next message opens a new one."
    end

    def reopen
      if @lead.update(closed_at: nil)
        redirect_to admin_lead_path(@lead), notice: "Lead reopened."
      else
        redirect_to admin_lead_path(@lead), alert: @lead.errors.full_messages.to_sentence
      end
    end

    private

    def set_lead
      @lead = Lead.find(params[:id])
    end

    def lead_params
      params.require(:lead).permit(:instagram_conversation_id, :stage, :closed)
    end
  end
end
