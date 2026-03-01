class DropConversationMemoriesAndCrmLeads < ActiveRecord::Migration[8.0]
  def up
    drop_table :conversation_memories if table_exists?(:conversation_memories)
    drop_table :crm_leads if table_exists?(:crm_leads)
  end

  def down
    create_table :conversation_memories do |t|
      t.references :instagram_conversation, null: false, foreign_key: true, index: { unique: true }
      t.string :customer_name
      t.string :product_of_interest
      t.string :budget
      t.string :location
      t.boolean :financing_interest
      t.string :timeline_to_buy
      t.boolean :wants_human, null: false, default: false
      t.integer :intent_score, null: false, default: 0
      t.string :last_classification
      t.text :objections
      t.jsonb :extracted_facts, null: false, default: {}
      t.timestamps
    end unless table_exists?(:conversation_memories)

    add_index :conversation_memories, :intent_score unless index_exists?(:conversation_memories, :intent_score)
    add_index :conversation_memories, :wants_human unless index_exists?(:conversation_memories, :wants_human)

    create_table :crm_leads do |t|
      t.references :instagram_conversation, null: false, foreign_key: true, index: { unique: true }
      t.string :lead_temperature, null: false, default: "unknown"
      t.integer :intent_score, null: false, default: 0
      t.string :status, null: false, default: "open"
      t.boolean :requested_handoff, null: false, default: false
      t.text :summary
      t.jsonb :contact_fields, null: false, default: {}
      t.jsonb :unanswered_questions, null: false, default: []
      t.timestamps
    end unless table_exists?(:crm_leads)

    add_index :crm_leads, :lead_temperature unless index_exists?(:crm_leads, :lead_temperature)
    add_index :crm_leads, :status unless index_exists?(:crm_leads, :status)
    add_index :crm_leads, :requested_handoff unless index_exists?(:crm_leads, :requested_handoff)
  end
end

