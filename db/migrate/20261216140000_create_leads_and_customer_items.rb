# A chat can be about several items, and a customer comes back for more. Each visit becomes a lead, each item
# a row, and what the customer told us stays on their contact instead of being wiped with the chat's state.
class CreateLeadsAndCustomerItems < ActiveRecord::Migration[8.1]
  def change
    change_table :instagram_contacts, bulk: true do |t|
      t.text :address
      t.string :language
      t.datetime :details_updated_at
    end

    create_table :leads do |t|
      t.references :instagram_conversation, null: false, foreign_key: { on_delete: :cascade }
      t.references :instagram_contact, null: false, foreign_key: { on_delete: :cascade }
      t.string :stage, null: false, default: "browsing"
      t.datetime :ready_at
      t.datetime :emailed_at
      t.datetime :closed_at
      t.timestamps
    end
    add_check_constraint :leads, "stage IN ('browsing', 'interested', 'contactable', 'ready')", name: "leads_stage"
    # One open lead per chat: the next message after a closed one opens a new lead.
    add_index :leads, :instagram_conversation_id, unique: true, where: "closed_at IS NULL", name: "index_leads_one_open_per_conversation"

    create_table :customer_items do |t|
      t.references :instagram_contact, null: false, foreign_key: { on_delete: :cascade }
      t.references :instagram_conversation, null: false, foreign_key: { on_delete: :cascade }
      t.references :lead, foreign_key: { on_delete: :nullify }
      t.references :first_message, foreign_key: { to_table: :instagram_messages, on_delete: :nullify }
      t.integer :number, null: false
      t.string :source, null: false
      t.string :order_type, null: false, default: "unknown"
      t.string :name
      t.string :url
      t.string :media_id
      t.text :description
      t.string :variant
      t.decimal :price, precision: 10, scale: 2
      t.string :currency
      t.decimal :vat, precision: 10, scale: 2
      t.string :status, null: false, default: "asked"
      t.timestamps
    end
    add_check_constraint :customer_items, "source IN ('link', 'our_post', 'screenshot', 'description')", name: "customer_items_source"
    add_check_constraint :customer_items, "order_type IN ('custom', 'in_stock', 'unknown')", name: "customer_items_order_type"
    add_check_constraint :customer_items, "status IN ('asked', 'wants', 'declined', 'ordered')", name: "customer_items_status"
    add_index :customer_items, %i[lead_id number], unique: true
    add_index :customer_items, %i[lead_id url], unique: true, where: "url IS NOT NULL"
    add_index :customer_items, %i[lead_id media_id], unique: true, where: "media_id IS NOT NULL"

    change_table :instagram_conversations, bulk: true do |t|
      t.text :summary
      t.bigint :summary_through_message_id
      t.datetime :summary_updated_at
    end
  end
end
