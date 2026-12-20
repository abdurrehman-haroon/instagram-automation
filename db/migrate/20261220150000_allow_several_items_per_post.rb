# A post of ours can show several items, and each becomes its own customer item.
class AllowSeveralItemsPerPost < ActiveRecord::Migration[8.1]
  def change
    remove_index :customer_items, [ :lead_id, :media_id ], unique: true, where: "media_id IS NOT NULL",
      name: "index_customer_items_on_lead_id_and_media_id"
    add_index :customer_items, [ :lead_id, :media_id, :name ], unique: true, where: "media_id IS NOT NULL",
      nulls_not_distinct: true, name: "index_customer_items_on_lead_id_media_id_and_name"
  end
end
