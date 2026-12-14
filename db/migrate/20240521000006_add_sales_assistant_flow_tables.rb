class AddSalesAssistantFlowTables < ActiveRecord::Migration[8.0]
  def change
    change_table :instagram_conversations, bulk: true do |t|
      t.string :instagram_user_id
      t.string :instagram_thread_id
      t.string :page_account_id
      t.string :lead_stage, null: false, default: "unknown"
      t.string :assigned_human_id
      t.datetime :escalation_requested_at
      t.text :rolling_summary
      t.jsonb :handoff_payload, null: false, default: {}
      t.string :last_classification
    end

    add_index :instagram_conversations, :instagram_user_id
    add_index :instagram_conversations, :instagram_thread_id
    add_index :instagram_conversations, :page_account_id
    add_index :instagram_conversations, :lead_stage
    add_index :instagram_conversations, :status

    change_table :instagram_messages, bulk: true do |t|
      t.string :role
      t.string :source, null: false, default: "instagram"
      t.string :external_message_id
      t.text :content
      t.jsonb :raw_payload, null: false, default: {}
      t.datetime :received_at
      t.jsonb :llm_metadata, null: false, default: {}
    end

    add_index :instagram_messages, :source
    add_index :instagram_messages, :role
    add_index :instagram_messages, :external_message_id
    add_index :instagram_messages, [ :instagram_account_id, :external_message_id ], unique: true, where: "external_message_id IS NOT NULL", name: "idx_instagram_messages_account_external_id"

    reversible do |dir|
      dir.up do
        execute <<~SQL.squish
          UPDATE instagram_messages
          SET role = CASE direction
            WHEN 'inbound' THEN 'customer'
            WHEN 'outbound' THEN 'assistant'
            ELSE 'system'
          END
          WHERE role IS NULL
        SQL

        execute <<~SQL.squish
          UPDATE instagram_messages
          SET external_message_id = platform_message_id
          WHERE external_message_id IS NULL
        SQL

        execute <<~SQL.squish
          UPDATE instagram_messages
          SET content = text
          WHERE content IS NULL
        SQL

        execute <<~SQL.squish
          UPDATE instagram_messages
          SET raw_payload = payload
          WHERE raw_payload = '{}'::jsonb AND payload IS NOT NULL
        SQL

        execute <<~SQL.squish
          UPDATE instagram_conversations c
          SET instagram_user_id = ic.ig_scoped_user_id
          FROM instagram_contacts ic
          WHERE c.instagram_contact_id = ic.id
            AND c.instagram_user_id IS NULL
        SQL
      end
    end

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
    end

    add_index :conversation_memories, :intent_score
    add_index :conversation_memories, :wants_human

    create_table :business_contexts do |t|
      t.references :instagram_account, null: true, foreign_key: true
      t.string :page_account_id, null: false
      t.string :tone_of_voice, null: false, default: "concise,friendly,sales"
      t.text :company_description
      t.jsonb :faq, null: false, default: {}
      t.text :product_policy_context
      t.jsonb :escalation_rules, null: false, default: {}
      t.text :business_hours
      t.text :allowed_claims
      t.text :disallowed_claims
      t.boolean :active, null: false, default: true
      t.timestamps
    end

    add_index :business_contexts, :page_account_id, unique: true
    add_index :business_contexts, :active

    create_table :crm_leads do |t|
      t.references :instagram_conversation, null: false, foreign_key: true, index: { unique: true }
      t.string :lead_temperature, null: false, default: "unknown"
      t.integer :intent_score, null: false, default: 0
      t.string :status, null: false, default: "open"
      t.boolean :requested_handoff, null: false, default: false
      t.text :summary
      t.jsonb :contact_fields, null: false, default: {}
      t.jsonb :unanswered_questions, null: false, default: []
      t.jsonb :payload, null: false, default: {}
      t.timestamps
    end

    add_index :crm_leads, :lead_temperature
    add_index :crm_leads, :status
    add_index :crm_leads, :requested_handoff
  end
end
