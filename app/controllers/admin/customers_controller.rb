module Admin
  # Customers are Instagram contacts: they are created when they first message or comment, never by hand.
  # Each has one chat, which shows their details, so the old customer pages send people there.
  class CustomersController < BaseController
    before_action :set_customer, only: %i[show edit update destroy]

    def index
      redirect_to admin_instagram_conversations_path(q: params[:q].presence)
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

    def destroy
      @customer.destroy!
      redirect_to admin_instagram_conversations_path, notice: "Customer deleted, with their chat, leads and items."
    end

    private

    def set_customer
      @customer = InstagramContact.find(params[:id])
    end

    # The customer's chat, or their comments when they have only commented.
    def back_path
      conversation = @customer.instagram_conversations.first
      conversation ? admin_instagram_conversation_path(conversation) : admin_instagram_comments_path(sender_id: @customer.ig_scoped_user_id)
    end
    helper_method :back_path

    def customer_params
      permitted = params.require(:instagram_contact).permit(:name, :phone_number, :city, :address, :language)
      permitted.transform_values { |value| value.to_s.strip.presence }
    end
  end
end
