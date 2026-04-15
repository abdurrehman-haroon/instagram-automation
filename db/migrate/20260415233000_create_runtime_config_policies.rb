class CreateRuntimeConfigPolicies < ActiveRecord::Migration[8.0]
  def change
    create_table :prompt_profiles do |t|
      t.string :key, null: false
      t.integer :version, null: false, default: 1
      t.boolean :is_active, null: false, default: false
      t.string :name
      t.text :description
      t.jsonb :profile, null: false, default: {}

      t.timestamps
    end

    add_index :prompt_profiles, :key
    add_index :prompt_profiles, [ :key, :version ], unique: true
    add_index :prompt_profiles, :key, unique: true, where: "is_active = true", name: "idx_prompt_profiles_active_key"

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
    reversible do |dir|
      dir.up do
        execute <<~SQL
          CREATE UNIQUE INDEX idx_conversation_policies_active_key_flow
          ON conversation_policies (key, COALESCE(flow_slug, '__default__'))
          WHERE is_active = true;
        SQL
      end

      dir.down do
        execute "DROP INDEX IF EXISTS idx_conversation_policies_active_key_flow;"
      end
    end

    create_table :messaging_policies do |t|
      t.string :key, null: false
      t.integer :version, null: false, default: 1
      t.boolean :is_active, null: false, default: false
      t.string :name
      t.text :description
      t.jsonb :policy, null: false, default: {}

      t.timestamps
    end

    add_index :messaging_policies, :key
    add_index :messaging_policies, [ :key, :version ], unique: true
    add_index :messaging_policies, :key, unique: true, where: "is_active = true", name: "idx_messaging_policies_active_key"
  end
end
