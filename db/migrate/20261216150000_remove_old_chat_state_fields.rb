# Items, leads and customer details moved to their own tables (20261216140000), so the old copies in the chat's
# state and the lead_level column are no longer read. This deletes them; down restores the column, empty.
class RemoveOldChatStateFields < ActiveRecord::Migration[8.1]
  OLD_KEYS = %w[product_reference_type product_reference_value product_reference_metadata custom_order_prices
    customer_details buyer_intent_strength image_description].freeze

  def up
    execute <<~SQL
      UPDATE instagram_conversations
      SET conversation_state = conversation_state - ARRAY[#{OLD_KEYS.map { |key| connection.quote(key) }.join(", ")}]::text[]
      WHERE conversation_state ?| ARRAY[#{OLD_KEYS.map { |key| connection.quote(key) }.join(", ")}]::text[]
    SQL
    remove_check_constraint :instagram_conversations, name: "instagram_conversations_lead_level"
    remove_column :instagram_conversations, :lead_level
  end

  def down
    add_column :instagram_conversations, :lead_level, :string
    add_check_constraint :instagram_conversations, "lead_level IN ('interested', 'contactable', 'ready')", name: "instagram_conversations_lead_level"
  end
end
