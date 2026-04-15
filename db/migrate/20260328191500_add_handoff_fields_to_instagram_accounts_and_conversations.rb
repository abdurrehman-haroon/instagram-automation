class AddHandoffFieldsToInstagramAccountsAndConversations < ActiveRecord::Migration[8.0]
  def change
    add_column :instagram_accounts, :email, :string

    change_table :instagram_conversations, bulk: true do |t|
      t.boolean :handoff_active, null: false, default: false
      t.datetime :handoff_at
      t.jsonb :handoff_summary, null: false, default: {}
      t.datetime :last_human_message_at
      t.datetime :ai_batch_until
      t.bigint :last_ai_processed_message_id
    end

    add_index :instagram_conversations, :handoff_active
    add_index :instagram_conversations, :ai_batch_until
    add_index :instagram_conversations, :last_ai_processed_message_id
  end
end
