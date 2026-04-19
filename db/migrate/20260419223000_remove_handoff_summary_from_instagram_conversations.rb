class RemoveHandoffSummaryFromInstagramConversations < ActiveRecord::Migration[8.0]
  def change
    remove_column :instagram_conversations, :handoff_summary, :jsonb, default: {}, null: false
  end
end
