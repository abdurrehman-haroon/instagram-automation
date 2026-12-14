class RefactorInstagramMessagesForStatusableAndMetadata < ActiveRecord::Migration[8.0]
  def up
    create_table :instagram_message_llm_metadata do |t|
      t.references :instagram_message, null: false, foreign_key: true, index: { unique: true }
      t.jsonb :payload, null: false, default: {}
      t.timestamps
    end unless table_exists?(:instagram_message_llm_metadata)

    add_reference :instagram_messages, :status, foreign_key: true unless column_exists?(:instagram_messages, :status_id)
    add_reference :instagram_messages, :disposition, foreign_key: true unless column_exists?(:instagram_messages, :disposition_id)

    owner_id = ensure_owner_account_id!
    ensure_message_statuses!(owner_id)
    backfill_message_statuses!(owner_id)

    copy_llm_metadata_column!

    remove_indexes_for_column!(:instagram_messages, "external_message_id")

    remove_column :instagram_messages, :source if column_exists?(:instagram_messages, :source)
    remove_column :instagram_messages, :event_type if column_exists?(:instagram_messages, :event_type)
    remove_column :instagram_messages, :message_type if column_exists?(:instagram_messages, :message_type)
    remove_column :instagram_messages, :status if column_exists?(:instagram_messages, :status)
    remove_column :instagram_messages, :external_message_id if column_exists?(:instagram_messages, :external_message_id)
    remove_column :instagram_messages, :reply_to_platform_message_id if column_exists?(:instagram_messages, :reply_to_platform_message_id)
    remove_column :instagram_messages, :llm_metadata if column_exists?(:instagram_messages, :llm_metadata)

    ensure_unique_index!(:instagram_messages, :platform_message_id, name: "idx_instagram_messages_platform_id_unique", where: "platform_message_id IS NOT NULL")

    change_column_null :instagram_messages, :status_id, false
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "instagram_messages refactor is irreversible"
  end

  private

  def ensure_owner_account_id!
    account_id = select_value("SELECT id FROM instagram_accounts ORDER BY id ASC LIMIT 1")
    return account_id if account_id.present?

    select_value(<<~SQL)
      INSERT INTO instagram_accounts (created_at, updated_at)
      VALUES (NOW(), NOW())
      RETURNING id
    SQL
  end

  def ensure_message_statuses!(owner_id)
    rows = [
      [ "Message Received", "message_received", 110 ],
      [ "Message Sent", "message_sent", 120 ],
      [ "Message Failed", "message_failed", 130 ],
      [ "Message Draft", "message_draft", 140 ]
    ]

    rows.each do |name, slug, position|
      execute <<~SQL
        INSERT INTO statuses (statusable_type, statusable_id, name, slug, position, requires_disposition, created_at, updated_at)
        VALUES ('InstagramAccount', #{owner_id}, #{quote(name)}, #{quote(slug)}, #{position}, FALSE, NOW(), NOW())
        ON CONFLICT (statusable_type, statusable_id, slug)
        DO UPDATE SET
          name = EXCLUDED.name,
          position = EXCLUDED.position,
          requires_disposition = EXCLUDED.requires_disposition,
          updated_at = NOW()
      SQL
    end
  end

  def backfill_message_statuses!(owner_id)
    received_id = status_id_for(owner_id, "message_received")
    sent_id = status_id_for(owner_id, "message_sent")
    failed_id = status_id_for(owner_id, "message_failed")
    draft_id = status_id_for(owner_id, "message_draft")

    if column_exists?(:instagram_messages, :status)
      execute <<~SQL
        UPDATE instagram_messages
        SET status_id = CASE
          WHEN status = 'sent' THEN #{sent_id}
          WHEN status = 'failed' THEN #{failed_id}
          WHEN status = 'draft' THEN #{draft_id}
          ELSE #{received_id}
        END
        WHERE status_id IS NULL
      SQL
    else
      execute("UPDATE instagram_messages SET status_id = #{received_id} WHERE status_id IS NULL")
    end
  end

  def copy_llm_metadata_column!
    return unless column_exists?(:instagram_messages, :llm_metadata)

    execute <<~SQL
      INSERT INTO instagram_message_llm_metadata (instagram_message_id, payload, created_at, updated_at)
      SELECT id, COALESCE(llm_metadata, '{}'::jsonb), NOW(), NOW()
      FROM instagram_messages
      WHERE COALESCE(llm_metadata, '{}'::jsonb) <> '{}'::jsonb
      ON CONFLICT (instagram_message_id)
      DO UPDATE SET payload = EXCLUDED.payload, updated_at = NOW()
    SQL
  end

  def status_id_for(owner_id, slug)
    select_value(<<~SQL)
      SELECT id FROM statuses
      WHERE statusable_type = 'InstagramAccount'
        AND statusable_id = #{owner_id}
        AND slug = #{quote(slug)}
      LIMIT 1
    SQL
  end

  def ensure_unique_index!(table, columns, name:, where: nil)
    existing = indexes(table).find { |index| index.name == name }
    if existing
      return if existing.unique

      remove_index table, name: name
    end

    options = { unique: true, name: name }
    options[:where] = where if where.present?
    add_index table, columns, **options
  end

  def remove_indexes_for_column!(table, column_name)
    indexes(table)
      .select { |index| index.columns == [ column_name.to_s ] }
      .each { |index| remove_index(table, name: index.name) }
  end
end
