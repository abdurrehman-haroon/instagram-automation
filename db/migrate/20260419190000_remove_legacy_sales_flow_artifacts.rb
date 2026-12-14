class RemoveLegacySalesFlowArtifacts < ActiveRecord::Migration[8.0]
  def up
    remove_column :instagram_conversations, :sales_checkpoint_state, :jsonb if column_exists?(:instagram_conversations, :sales_checkpoint_state)
    drop_table :instagram_account_checkpoint_flows, if_exists: true
    drop_table :conversation_policies, if_exists: true
  end

  def down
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

    create_table :conversation_policies do |t|
      t.string :key, null: false
      t.string :flow_slug
      t.integer :version, null: false, default: 1
      t.string :mode, null: false, default: "hybrid_soft_gate"
      t.boolean :is_active, null: false, default: false
      t.string :name
      t.text :description
      t.jsonb :policy, null: false, default: {}
      t.timestamps
    end

    add_index :conversation_policies, :key
    add_index :conversation_policies, :flow_slug
    add_index :conversation_policies, [ :key, :flow_slug, :version ], unique: true, name: "idx_conversation_policies_key_flow_version"
    execute <<~SQL
      CREATE UNIQUE INDEX idx_conversation_policies_active_key_flow
      ON conversation_policies (key, COALESCE(flow_slug, '__default__'))
      WHERE is_active = true;
    SQL

    add_column :instagram_conversations, :sales_checkpoint_state, :jsonb, null: false, default: {}
  end
end
