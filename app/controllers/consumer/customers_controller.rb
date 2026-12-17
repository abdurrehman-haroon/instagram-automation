module Consumer
  # A customer's details are edited here and shown on their chat. Each customer has one chat, so the old
  # customer pages send people there.
  class CustomersController < ApplicationController
    before_action :set_customer, only: %i[show edit update]

    def index
      redirect_to conversations_path(q: params[:q].presence)
    end

    def show
      redirect_to back_path
    end

    def edit
    end

    def update
      if @customer.update(customer_params.merge(details_updated_at: Time.current))
        redirect_to back_path, notice: "Customer saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def set_customer
      @customer = InstagramContact.find(params[:id])
    end

    # The customer's chat, or this form for someone who has only commented.
    def back_path
      conversation = @customer.instagram_conversations.first
      conversation ? conversation_path(conversation) : edit_customer_path(@customer)
    end
    helper_method :back_path

    def customer_params
      params.require(:instagram_contact).permit(:name, :phone_number, :city, :address, :language).transform_values { |value| value.to_s.strip.presence }
    end
  end
end
