class RefactorWorkflowAndRemoveBusinessContext < ActiveRecord::Migration[8.0]
  def up
    create_table :flows do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.timestamps
    end
    add_index :flows, :slug, unique: true

    create_table :statuses do |t|
      t.references :flow, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.integer :position, null: false, default: 0
      t.boolean :is_default, null: false, default: false
      t.boolean :is_final, null: false, default: false
      t.boolean :requires_disposition, null: false, default: false
      t.timestamps
    end
    add_index :statuses, [ :flow_id, :slug ], unique: true
    add_index :statuses, [ :flow_id, :position ]

    create_table :dispositions do |t|
      t.references :status, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.integer :position, null: false, default: 0
      t.boolean :is_active, null: false, default: true
      t.timestamps
    end
    add_index :dispositions, [ :status_id, :slug ], unique: true
    add_index :dispositions, [ :status_id, :position ]

    create_table :status_transitions do |t|
      t.string :statusable_type, null: false
      t.bigint :statusable_id, null: false
      t.references :from_status, foreign_key: { to_table: :statuses }
      t.references :to_status, null: false, foreign_key: { to_table: :statuses }
      t.references :from_disposition, foreign_key: { to_table: :dispositions }
      t.references :to_disposition, foreign_key: { to_table: :dispositions }
      t.bigint :changed_by_id
      t.text :notes
      t.timestamps
    end
    add_index :status_transitions, [ :statusable_type, :statusable_id, :created_at ], name: "idx_status_transitions_statusable_created_at"
    add_index :status_transitions, :changed_by_id

    add_reference :instagram_conversations, :status, foreign_key: true
    add_reference :instagram_conversations, :disposition, foreign_key: true

    seed_default_workflow!
    backfill_conversation_workflow!

    change_column_null :instagram_conversations, :status_id, false

    remove_legacy_conversation_columns!

    drop_table :business_contexts if table_exists?(:business_contexts)
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Workflow refactor is irreversible"
  end

  private

  def seed_default_workflow!
    flow_id = select_value(<<~SQL)
      INSERT INTO flows (name, slug, created_at, updated_at)
      VALUES ('Instagram DM', 'instagram_dm', NOW(), NOW())
      ON CONFLICT (slug)
      DO UPDATE SET name = EXCLUDED.name, updated_at = NOW()
      RETURNING id
    SQL

    statuses = [
      [ "Active", "active", 10, true, false, true ],
      [ "Escalated", "escalated", 20, false, false, false ],
      [ "Closed", "closed", 30, false, true, false ]
    ]

    status_ids = {}
    statuses.each do |name, slug, position, is_default, is_final, requires_disposition|
      status_ids[slug] = select_value(<<~SQL)
        INSERT INTO statuses (flow_id, name, slug, position, is_default, is_final, requires_disposition, created_at, updated_at)
        VALUES (#{flow_id}, #{quote(name)}, #{quote(slug)}, #{position}, #{is_default ? 'TRUE' : 'FALSE'}, #{is_final ? 'TRUE' : 'FALSE'}, #{requires_disposition ? 'TRUE' : 'FALSE'}, NOW(), NOW())
        ON CONFLICT (flow_id, slug)
        DO UPDATE SET
          name = EXCLUDED.name,
          position = EXCLUDED.position,
          is_default = EXCLUDED.is_default,
          is_final = EXCLUDED.is_final,
          requires_disposition = EXCLUDED.requires_disposition,
          updated_at = NOW()
        RETURNING id
      SQL
    end

    active_dispositions = [
      [ "General", "general", 10 ],
      [ "Greeting", "greeting", 20 ],
      [ "FAQ", "faq", 30 ],
      [ "Product Inquiry", "product_inquiry", 40 ],
      [ "Pricing Request", "pricing_request", 50 ],
      [ "Financing Request", "financing_request", 60 ],
      [ "Location Request", "location_request", 70 ],
      [ "Human Request", "human_request", 80 ],
      [ "High Intent", "high_intent", 90 ],
      [ "Complaint", "complaint", 100 ]
    ]

    closed_dispositions = [
      [ "Spam", "spam", 10 ],
      [ "Resolved", "resolved", 20 ]
    ]

    upsert_dispositions!(status_id: status_ids.fetch("active"), rows: active_dispositions)
    upsert_dispositions!(status_id: status_ids.fetch("closed"), rows: closed_dispositions)
  end

  def upsert_dispositions!(status_id:, rows:)
    rows.each do |name, slug, position|
      execute(<<~SQL)
        INSERT INTO dispositions (status_id, name, slug, position, is_active, created_at, updated_at)
        VALUES (#{status_id}, #{quote(name)}, #{quote(slug)}, #{position}, TRUE, NOW(), NOW())
        ON CONFLICT (status_id, slug)
        DO UPDATE SET
          name = EXCLUDED.name,
          position = EXCLUDED.position,
          is_active = TRUE,
          updated_at = NOW()
      SQL
    end
  end

  def backfill_conversation_workflow!
    active_id = select_value("SELECT s.id FROM statuses s INNER JOIN flows f ON f.id = s.flow_id WHERE f.slug = 'instagram_dm' AND s.slug = 'active' LIMIT 1")
    escalated_id = select_value("SELECT s.id FROM statuses s INNER JOIN flows f ON f.id = s.flow_id WHERE f.slug = 'instagram_dm' AND s.slug = 'escalated' LIMIT 1")
    closed_id = select_value("SELECT s.id FROM statuses s INNER JOIN flows f ON f.id = s.flow_id WHERE f.slug = 'instagram_dm' AND s.slug = 'closed' LIMIT 1")

    if column_exists?(:instagram_conversations, :status)
      execute(<<~SQL)
        UPDATE instagram_conversations
        SET status_id = CASE
          WHEN status = 'escalated' THEN #{escalated_id}
          WHEN status = 'closed' THEN #{closed_id}
          ELSE #{active_id}
        END
        WHERE status_id IS NULL
      SQL
    else
      execute("UPDATE instagram_conversations SET status_id = #{active_id} WHERE status_id IS NULL")
    end

    return unless column_exists?(:instagram_conversations, :last_classification)

    execute(<<~SQL)
      UPDATE instagram_conversations c
      SET disposition_id = d.id
      FROM dispositions d
      INNER JOIN statuses s ON s.id = d.status_id
      WHERE c.status_id = s.id
        AND c.disposition_id IS NULL
        AND d.slug = CASE c.last_classification
          WHEN 'greeting' THEN 'greeting'
          WHEN 'faq' THEN 'faq'
          WHEN 'product_inquiry' THEN 'product_inquiry'
          WHEN 'pricing_request' THEN 'pricing_request'
          WHEN 'financing_request' THEN 'financing_request'
          WHEN 'location_showroom_request' THEN 'location_request'
          WHEN 'asks_for_human' THEN 'human_request'
          WHEN 'high_intent_buyer' THEN 'high_intent'
          WHEN 'complaint' THEN 'complaint'
          WHEN 'spam' THEN 'spam'
          ELSE 'general'
        END
    SQL
  end

  def remove_legacy_conversation_columns!
    remove_index :instagram_conversations, :status if index_exists?(:instagram_conversations, :status)
    remove_index :instagram_conversations, :lead_stage if index_exists?(:instagram_conversations, :lead_stage)
    remove_index :instagram_conversations, :page_account_id if index_exists?(:instagram_conversations, :page_account_id)

    remove_column :instagram_conversations, :status if column_exists?(:instagram_conversations, :status)
    remove_column :instagram_conversations, :page_account_id if column_exists?(:instagram_conversations, :page_account_id)
    remove_column :instagram_conversations, :lead_stage if column_exists?(:instagram_conversations, :lead_stage)
    remove_column :instagram_conversations, :assigned_human_id if column_exists?(:instagram_conversations, :assigned_human_id)
    remove_column :instagram_conversations, :escalation_requested_at if column_exists?(:instagram_conversations, :escalation_requested_at)
    remove_column :instagram_conversations, :rolling_summary if column_exists?(:instagram_conversations, :rolling_summary)
    remove_column :instagram_conversations, :handoff_payload if column_exists?(:instagram_conversations, :handoff_payload)
    remove_column :instagram_conversations, :last_classification if column_exists?(:instagram_conversations, :last_classification)
  end
end
