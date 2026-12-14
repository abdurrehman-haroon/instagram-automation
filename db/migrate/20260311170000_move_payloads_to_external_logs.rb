class MovePayloadsToExternalLogs < ActiveRecord::Migration[8.0]
  def up
    create_external_logs_table!

    add_external_log_reference!(:incoming_webhooks)
    add_external_log_reference!(:instagram_contacts)
    add_external_log_reference!(:instagram_conversations)
    add_external_log_reference!(:instagram_messages)
    add_external_log_reference!(:instagram_message_llm_metadata)
    add_external_log_reference!(:crm_leads)

    backfill_single_payload!(table: :incoming_webhooks, loggable_type: "IncomingWebhook", payload_column: :payload)
    backfill_single_payload!(table: :instagram_contacts, loggable_type: "InstagramContact", payload_column: :payload)
    backfill_single_payload!(table: :instagram_conversations, loggable_type: "InstagramConversation", payload_column: :payload)
    backfill_instagram_messages_payloads!
    backfill_single_payload!(table: :instagram_message_llm_metadata, loggable_type: "InstagramMessageLlmMetadata", payload_column: :payload)
    backfill_single_payload!(table: :crm_leads, loggable_type: "CrmLead", payload_column: :payload)

    remove_column :incoming_webhooks, :payload if column_exists?(:incoming_webhooks, :payload)
    remove_column :instagram_contacts, :payload if column_exists?(:instagram_contacts, :payload)
    remove_column :instagram_conversations, :payload if column_exists?(:instagram_conversations, :payload)
    remove_column :instagram_messages, :payload if column_exists?(:instagram_messages, :payload)
    remove_column :instagram_messages, :raw_payload if column_exists?(:instagram_messages, :raw_payload)
    remove_column :instagram_message_llm_metadata, :payload if column_exists?(:instagram_message_llm_metadata, :payload)
    remove_column :crm_leads, :payload if column_exists?(:crm_leads, :payload)
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Payload externalization is irreversible"
  end

  private

  def create_external_logs_table!
    unless table_exists?(:external_logs)
      create_table :external_logs do |t|
        t.string :loggable_type, null: false
        t.bigint :loggable_id, null: false
        t.jsonb :payload, null: false, default: {}
        t.timestamps
      end
    end

    add_index :external_logs, [ :loggable_type, :loggable_id ], unique: true, name: "index_external_logs_on_loggable" unless index_name_exists?(:external_logs, "index_external_logs_on_loggable")
  end

  def add_external_log_reference!(table)
    return unless table_exists?(table)
    return if column_exists?(table, :external_log_id)

    add_reference table, :external_log, foreign_key: true
  end

  def backfill_single_payload!(table:, loggable_type:, payload_column:)
    return unless table_exists?(table)
    return unless column_exists?(table, payload_column)
    return unless column_exists?(table, :external_log_id)

    payload_sql = "COALESCE(#{payload_column}, '{}'::jsonb)"

    execute <<~SQL
      INSERT INTO external_logs (loggable_type, loggable_id, payload, created_at, updated_at)
      SELECT #{quote(loggable_type)}, id, #{payload_sql}, NOW(), NOW()
      FROM #{table}
      ON CONFLICT (loggable_type, loggable_id)
      DO UPDATE SET payload = EXCLUDED.payload, updated_at = NOW()
    SQL

    execute <<~SQL
      UPDATE #{table} t
      SET external_log_id = l.id
      FROM external_logs l
      WHERE l.loggable_type = #{quote(loggable_type)}
        AND l.loggable_id = t.id
        AND (t.external_log_id IS NULL OR t.external_log_id <> l.id)
    SQL
  end

  def backfill_instagram_messages_payloads!
    table = :instagram_messages
    return unless table_exists?(table)
    return unless column_exists?(table, :external_log_id)

    payload_fields = []
    payload_fields << "'payload', COALESCE(payload, '{}'::jsonb)" if column_exists?(table, :payload)
    payload_fields << "'raw_payload', COALESCE(raw_payload, '{}'::jsonb)" if column_exists?(table, :raw_payload)
    payload_expr = payload_fields.empty? ? "'{}'::jsonb" : "jsonb_build_object(#{payload_fields.join(', ')})"

    execute <<~SQL
      INSERT INTO external_logs (loggable_type, loggable_id, payload, created_at, updated_at)
      SELECT 'InstagramMessage', id, #{payload_expr}, NOW(), NOW()
      FROM instagram_messages
      ON CONFLICT (loggable_type, loggable_id)
      DO UPDATE SET payload = EXCLUDED.payload, updated_at = NOW()
    SQL

    execute <<~SQL
      UPDATE instagram_messages t
      SET external_log_id = l.id
      FROM external_logs l
      WHERE l.loggable_type = 'InstagramMessage'
        AND l.loggable_id = t.id
        AND (t.external_log_id IS NULL OR t.external_log_id <> l.id)
    SQL
  end
end
