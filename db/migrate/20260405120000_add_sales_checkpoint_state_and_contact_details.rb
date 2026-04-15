class AddSalesCheckpointStateAndContactDetails < ActiveRecord::Migration[8.0]
  def change
    add_column :instagram_conversations, :sales_checkpoint_state, :jsonb, null: false, default: {}
    add_column :instagram_contacts, :phone_number, :string
    add_column :instagram_contacts, :city, :string
  end
end
