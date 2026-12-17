module Consumer
  class LeadsController < ApplicationController
    before_action :set_lead, only: %i[show close reopen]

    def index
      @leads = Lead.includes(:instagram_contact, :customer_items).newest_first
      @leads = params[:state] == "closed" ? @leads.closed : @leads.open
      @leads = @leads.where(stage: params[:stage]) if params[:stage].presence_in(Lead::STAGES)
      @leads = @leads.limit(200)
    end

    def show
      @contact = @lead.instagram_contact
      @conversation = @lead.instagram_conversation
    end

    def close
      @lead.close!
      redirect_to lead_path(@lead), notice: "Lead closed. The customer's next message opens a new one."
    end

    def reopen
      if @lead.update(closed_at: nil)
        redirect_to lead_path(@lead), notice: "Lead reopened."
      else
        redirect_to lead_path(@lead), alert: @lead.errors.full_messages.to_sentence
      end
    end

    private

    def set_lead
      @lead = Lead.find(params[:id])
    end
  end
end
