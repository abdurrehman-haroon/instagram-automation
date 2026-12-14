class CreateInstagramMessagingTables < ActiveRecord::Migration[8.0]
  def change
    create_table :instagram_contacts do |t|
      t.references :instagram_account, null: false, foreign_key: true
      t.string :ig_scoped_user_id, null: false
      t.string :username
      t.string :name
      t.string :profile_picture_url
      t.datetime :last_seen_at
      t.jsonb :payload, null: false, default: {}
      t.timestamps
    end

    add_index :instagram_contacts, [ :instagram_account_id, :ig_scoped_user_id ], unique: true, name: "index_instagram_contacts_on_account_and_igsid"
    add_index :instagram_contacts, :last_seen_at

    create_table :instagram_conversations do |t|
      t.references :instagram_account, null: false, foreign_key: true
      t.references :instagram_contact, null: false, foreign_key: true
      t.string :platform_conversation_id
      t.string :status, null: false, default: "active"
      t.datetime :started_at
      t.datetime :last_message_at
      t.jsonb :payload, null: false, default: {}
      t.timestamps
    end

    add_index :instagram_conversations, [ :instagram_account_id, :instagram_contact_id ], unique: true, name: "index_instagram_conversations_on_account_and_contact"
    add_index :instagram_conversations, :platform_conversation_id
    add_index :instagram_conversations, :last_message_at

    create_table :instagram_messages do |t|
      t.references :instagram_account, null: false, foreign_key: true
      t.references :instagram_contact, null: false, foreign_key: true
      t.references :instagram_conversation, null: false, foreign_key: true
      t.references :incoming_webhook, null: true, foreign_key: true
      t.string :platform_message_id
      t.string :direction, null: false
      t.string :event_type, null: false, default: "message"
      t.string :message_type, null: false, default: "text"
      t.text :text
      t.string :status, null: false, default: "received"
      t.datetime :sent_at
      t.datetime :read_at
      t.string :reply_to_platform_message_id
      t.jsonb :payload, null: false, default: {}
      t.timestamps
    end

    add_index :instagram_messages, [ :instagram_account_id, :platform_message_id ], unique: true, where: "platform_message_id IS NOT NULL", name: "index_instagram_messages_on_account_and_platform_id"
    add_index :instagram_messages, :sent_at
    add_index :instagram_messages, :event_type
    add_index :instagram_messages, [ :instagram_conversation_id, :sent_at ], name: "index_instagram_messages_on_conversation_and_sent_at"
  end
end
