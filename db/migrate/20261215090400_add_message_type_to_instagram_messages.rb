class AddMessageTypeToInstagramMessages < ActiveRecord::Migration[8.1]
  def change
    # What kind of message this is, for the dashboard. Set when the message is saved;
    # older messages are filled in by bin/rails messages:backfill_types.
    add_column :instagram_messages, :message_type, :string, null: false, default: "text"
    add_check_constraint :instagram_messages,
      "message_type IN ('button_tap', 'voice_note', 'image', 'video', 'story_reply', 'story_mention', 'shared_post', 'file', 'text', 'follow_up', 'other')",
      name: "chk_instagram_messages_message_type"
    add_index :instagram_messages, %i[instagram_conversation_id message_type]
  end
end
