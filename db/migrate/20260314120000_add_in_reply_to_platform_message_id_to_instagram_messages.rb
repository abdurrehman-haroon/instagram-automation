class AddInReplyToPlatformMessageIdToInstagramMessages < ActiveRecord::Migration[8.0]
  def change
    add_column :instagram_messages, :in_reply_to_platform_message_id, :string

    add_index :instagram_messages,
      [ :instagram_conversation_id, :role, :in_reply_to_platform_message_id ],
      name: "idx_instagram_messages_reply_link"
  end
end
