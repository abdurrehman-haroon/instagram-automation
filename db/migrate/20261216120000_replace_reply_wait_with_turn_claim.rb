# Replies no longer wait on a timer before the AI is called. One worker at a time takes a conversation,
# and drops its draft if a newer message arrives before it sends. Only a message that points at a photo
# that hasn't arrived yet ("how much is this?") holds the send, for at most photo_wait_seconds.
class ReplaceReplyWaitWithTurnClaim < ActiveRecord::Migration[8.1]
  def change
    add_column :instagram_conversations, :ai_turn_claimed_until, :datetime
    remove_index :instagram_conversations, :ai_batch_until
    remove_column :instagram_conversations, :ai_batch_until, :datetime

    add_column :dm_settings, :photo_wait_seconds, :integer, null: false, default: 8
    remove_column :dm_settings, :reply_wait_short_seconds, :integer, null: false, default: 2
    remove_column :dm_settings, :reply_wait_seconds, :integer, null: false, default: 4
    remove_column :dm_settings, :reply_wait_long_seconds, :integer, null: false, default: 8
    remove_column :dm_settings, :reply_wait_max_seconds, :integer, null: false, default: 15
  end
end
