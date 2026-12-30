module Consumer
  class LeadsController < ApplicationController
    before_action :set_lead, only: %i[show close reopen]

    def index
      @leads = Lead.for_list(state: params[:state], stage: params[:stage], query: params[:q])
      @open_count = Lead.from_shoppers.open.count
      @closed_count = Lead.from_shoppers.closed.count
      @stage_counts = Lead.from_shoppers.open.group(:stage).count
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
