module Consumer
  # The team corrects an item, or marks it ordered. Items are added by the bot as customers send them.
  class ItemsController < ApplicationController
    before_action :set_item

    def edit
    end

    def update
      @item.details_from = "team"
      if @item.update(item_params)
        redirect_to lead_path(@lead), notice: "Item saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def mark_ordered
      @item.update!(status: "ordered")
      redirect_back_or_to lead_path(@lead), notice: "Item ##{@item.number} marked ordered."
    end

    private

    def set_item
      @lead = Lead.find(params[:lead_id])
      @item = @lead.customer_items.find(params[:id])
    end

    def item_params
      permitted = params.require(:customer_item).permit(:name, :status, :variant, :quantity, :price, :currency)
      %i[variant price currency].each { |key| permitted[key] = permitted[key].presence if permitted.key?(key) }
      permitted
    end
  end
end
