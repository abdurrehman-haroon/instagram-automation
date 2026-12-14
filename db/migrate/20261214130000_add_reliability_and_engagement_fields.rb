class AddReliabilityAndEngagementFields < ActiveRecord::Migration[8.1]
  def up
    add_column :instagram_accounts, :connection_error, :string
    add_column :instagram_accounts, :connection_alerted_at, :datetime
    add_column :instagram_conversations, :team_alerted_at, :datetime
    add_column :instagram_messages, :reaction, :string
    add_column :instagram_comments, :private_reply_sent_at, :datetime

    # The old default of 4 had no effect because history was never sent to the AI. Now that it is, 4 is too short.
    execute(<<~SQL)
      UPDATE prompt_profiles SET profile = jsonb_set(profile, '{max_context_messages}', '8')
      WHERE profile->>'max_context_messages' = '4'
    SQL
  end

  def down
    remove_column :instagram_accounts, :connection_error
    remove_column :instagram_accounts, :connection_alerted_at
    remove_column :instagram_conversations, :team_alerted_at
    remove_column :instagram_messages, :reaction
    remove_column :instagram_comments, :private_reply_sent_at
  end
end
