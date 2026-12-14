class CreateInstagramAccountCheckpointFlows < ActiveRecord::Migration[8.0]
  def change
    create_table :instagram_account_checkpoint_flows do |t|
      t.references :instagram_account, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.boolean :is_active, null: false, default: false
      t.jsonb :definition, null: false, default: {}
      t.timestamps
    end

    add_index :instagram_account_checkpoint_flows,
      [ :instagram_account_id, :slug ],
      unique: true,
      name: "idx_account_checkpoint_flows_slug"
    add_index :instagram_account_checkpoint_flows,
      [ :instagram_account_id, :is_active ],
      name: "idx_account_checkpoint_flows_active"
  end
end
