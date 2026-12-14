class CreateIncomingWebhooks < ActiveRecord::Migration[8.0]
  def change
    create_table :incoming_webhooks do |t|
      t.string :source, null: false
      t.string :object_type
      t.string :event_type
      t.string :entry_id
      t.string :sender_id
      t.string :recipient_id
      t.string :message_id
      t.boolean :signature_valid, null: false, default: true
      t.datetime :received_at, null: false
      t.jsonb :payload, null: false, default: {}
      t.timestamps
    end

    add_index :incoming_webhooks, :received_at
    add_index :incoming_webhooks, :message_id
    add_index :incoming_webhooks, [ :source, :event_type ]
    add_index :incoming_webhooks, [ :object_type, :entry_id ]
  end
end
