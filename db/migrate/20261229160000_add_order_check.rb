# How many of an item they want, and when the customer said the order they were shown is right.
class AddOrderCheck < ActiveRecord::Migration[8.1]
  def up
    add_column :customer_items, :quantity, :integer, null: false, default: 1
    add_check_constraint :customer_items, "quantity > 0", name: "customer_items_quantity"
    add_column :leads, :order_confirmed_at, :datetime
    # Until now an order was confirmed as soon as the team was emailed.
    execute "UPDATE leads SET order_confirmed_at = emailed_at"
  end

  def down
    remove_column :leads, :order_confirmed_at
    remove_column :customer_items, :quantity
  end
end
