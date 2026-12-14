# Messaging policies and prompt profiles were versioned JSON settings. What is still used moves to dm_settings.
# Forward only: the old prompt rules are not carried over, since the prompt now covers them.
class MoveRuntimeSettingsIntoDmSettings < ActiveRecord::Migration[8.1]
  def up
    add_column :dm_settings, :send_replies, :boolean, null: false, default: true
    add_column :dm_settings, :comment_private_replies, :boolean, null: false, default: true
    add_column :dm_settings, :max_context_messages, :integer, null: false, default: 6
    add_column :dm_settings, :assistant_rules, :text, array: true, null: false, default: []

    execute "INSERT INTO dm_settings (id, created_at, updated_at) VALUES (1, now(), now()) ON CONFLICT (id) DO NOTHING"
    execute <<~SQL
      UPDATE dm_settings SET
        send_replies = COALESCE((SELECT policy->>'default_send_mode' FROM messaging_policies
          WHERE is_active ORDER BY updated_at DESC LIMIT 1), 'live') = 'live',
        comment_private_replies = COALESCE((SELECT (policy->>'comment_private_replies')::boolean FROM messaging_policies
          WHERE is_active ORDER BY updated_at DESC LIMIT 1), true)
      WHERE id = 1
    SQL

    drop_table :messaging_policies
    drop_table :prompt_profiles
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
