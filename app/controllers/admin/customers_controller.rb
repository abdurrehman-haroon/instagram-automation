module Admin
  # Customers are Instagram contacts: they are created when they first message or comment, never by hand.
  class CustomersController < BaseController
    before_action :set_customer, only: %i[show edit update destroy]

    def index
      @customers = InstagramContact.left_joins(:leads, :customer_items)
        .select("instagram_contacts.*, COUNT(DISTINCT leads.id) AS leads_count, COUNT(DISTINCT customer_items.id) AS items_count")
        .group("instagram_contacts.id")
        .recent_first
      if params[:q].present?
        query = "%#{params[:q].strip}%"
        @customers = @customers.where(
          "instagram_contacts.name ILIKE :q OR instagram_contacts.username ILIKE :q OR instagram_contacts.phone_number ILIKE :q OR instagram_contacts.city ILIKE :q OR instagram_contacts.address ILIKE :q",
          q: query
        )
      end
      @customers = @customers.limit(200)
    end

    def show
      @conversation = @customer.instagram_conversations.first
      @leads = @customer.leads.includes(:customer_items).newest_first
      @loose_items = @customer.customer_items.where(lead_id: nil).newest_first
      @comments = InstagramComment.where(instagram_contact: @customer).recent_first.limit(10)
    end

    def edit
    end

    def update
      if @customer.update(customer_params.merge(details_updated_at: Time.current))
        redirect_to admin_customer_path(@customer), notice: "Customer saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @customer.destroy!
      redirect_to admin_customers_path, notice: "Customer deleted, with their chat, leads and items."
    end

    private

    def set_customer
      @customer = InstagramContact.find(params[:id])
    end

    def customer_params
      permitted = params.require(:instagram_contact).permit(:name, :phone_number, :city, :address, :language)
      permitted.transform_values { |value| value.to_s.strip.presence }
    end
  end
end
