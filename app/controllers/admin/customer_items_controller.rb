module Admin
  class CustomerItemsController < BaseController
    before_action :set_lead
    before_action :set_item, only: %i[edit update destroy mark_ordered]

    def new
      @item = @lead.customer_items.new(number: @lead.next_item_number, source: "description", order_type: "unknown", status: "asked")
    end

    def create
      @item = @lead.customer_items.new(item_params.merge(instagram_contact: @lead.instagram_contact, instagram_conversation: @lead.instagram_conversation))
      @item.details_from = "team"
      if @item.save
        redirect_to admin_lead_path(@lead), notice: "Item added."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      @item.details_from = "team"
      if @item.update(item_params)
        redirect_to admin_lead_path(@lead), notice: "Item saved."
      else
        render :edit, status: :unprocessable_entity
      end
    rescue ActiveRecord::RecordNotUnique
      @item.errors.add(:base, "Another item in this lead already has that number, link or post.")
      render :edit, status: :unprocessable_entity
    end

    def mark_ordered
      @item.update!(status: "ordered")
      redirect_back_or_to admin_lead_path(@lead), notice: "Item ##{@item.number} marked ordered."
    end

    def destroy
      @item.destroy!
      redirect_to admin_lead_path(@lead), notice: "Item deleted."
    end

    private

    def set_lead
      @lead = Lead.find(params[:lead_id])
    end

    def set_item
      @item = @lead.customer_items.find(params[:id])
    end

    def item_params
      permitted = params.require(:customer_item).permit(:number, :name, :source, :order_type, :status, :url, :media_id, :description, :variant, :quantity, :price, :currency)
      %i[url media_id description variant currency price].each { |key| permitted[key] = permitted[key].presence if permitted.key?(key) }
      permitted
    end
  end
end
