module Consumer
  class CustomersController < ApplicationController
    before_action :set_customer, only: %i[show edit update]

    def index
      @customers = InstagramContact.order(last_seen_at: :desc).limit(200)
      if params[:q].present?
        query = "%#{params[:q].strip}%"
        @customers = @customers.where("name ILIKE :q OR username ILIKE :q OR phone_number ILIKE :q OR city ILIKE :q", q: query)
      end
    end

    def show
      @conversation = @customer.instagram_conversations.first
      @leads = @customer.leads.includes(:customer_items).newest_first
    end

    def edit
    end

    def update
      if @customer.update(customer_params.merge(details_updated_at: Time.current))
        redirect_to customer_path(@customer), notice: "Customer saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def set_customer
      @customer = InstagramContact.find(params[:id])
    end

    def customer_params
      params.require(:instagram_contact).permit(:name, :phone_number, :city, :address, :language).transform_values { |value| value.to_s.strip.presence }
    end
  end
end
