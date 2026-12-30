# When the customer was first shown their order, for the "Where customers stop" counts.
class AddOrderShownAtToLeads < ActiveRecord::Migration[8.1]
  def change
    add_column :leads, :order_shown_at, :datetime
  end
end
