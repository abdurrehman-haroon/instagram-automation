class RemoveInstagramUserIdFromInstagramConversations < ActiveRecord::Migration[8.0]
  def change
    remove_index :instagram_conversations, :instagram_user_id, if_exists: true
    remove_column :instagram_conversations, :instagram_user_id, :string, if_exists: true
  end
end
