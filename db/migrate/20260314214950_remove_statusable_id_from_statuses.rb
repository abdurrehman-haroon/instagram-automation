class RemoveStatusableIdFromStatuses < ActiveRecord::Migration[8.0]
  MESSAGE_STATUS_SLUGS = %w[
    message_received
    message_sent
    message_failed
    message_draft
  ].freeze

  CONVERSATION_STATUS_SLUGS = %w[
    active
    escalated
    closed
  ].freeze

  def up
    return unless table_exists?(:statuses)
    return unless column_exists?(:statuses, :statusable_id)

    normalize_legacy_status_types!
    merge_duplicate_statuses!

    remove_index :statuses, name: "index_statuses_on_statusable_and_slug" if index_name_exists?(:statuses, "index_statuses_on_statusable_and_slug")
    remove_index :statuses, name: "index_statuses_on_statusable_and_position" if index_name_exists?(:statuses, "index_statuses_on_statusable_and_position")

    remove_column :statuses, :statusable_id, :bigint

    add_index :statuses, [ :statusable_type, :slug ], unique: true, name: "index_statuses_on_statusable_type_and_slug"
    add_index :statuses, [ :statusable_type, :position ], name: "index_statuses_on_statusable_type_and_position"
  end

  def down
    add_column :statuses, :statusable_id, :bigint, null: false, default: 0 unless column_exists?(:statuses, :statusable_id)

    remove_index :statuses, name: "index_statuses_on_statusable_type_and_slug" if index_name_exists?(:statuses, "index_statuses_on_statusable_type_and_slug")
    remove_index :statuses, name: "index_statuses_on_statusable_type_and_position" if index_name_exists?(:statuses, "index_statuses_on_statusable_type_and_position")

    add_index :statuses, [ :statusable_type, :statusable_id, :slug ], unique: true, name: "index_statuses_on_statusable_and_slug"
    add_index :statuses, [ :statusable_type, :statusable_id, :position ], name: "index_statuses_on_statusable_and_position"
  end

  private

  def normalize_legacy_status_types!
    execute <<~SQL
      UPDATE statuses
      SET statusable_type = 'InstagramMessage',
          updated_at = NOW()
      WHERE statusable_type = 'InstagramAccount'
        AND slug IN (#{quoted_list(MESSAGE_STATUS_SLUGS)})
    SQL

    execute <<~SQL
      UPDATE statuses
      SET statusable_type = 'InstagramConversation',
          updated_at = NOW()
      WHERE statusable_type = 'InstagramAccount'
        AND slug IN (#{quoted_list(CONVERSATION_STATUS_SLUGS)})
    SQL
  end

  def merge_duplicate_statuses!
    duplicate_keys.each do |statusable_type, slug|
      status_ids = select_values(<<~SQL)
        SELECT id
        FROM statuses
        WHERE statusable_type = #{quote(statusable_type)}
          AND slug = #{quote(slug)}
        ORDER BY CASE WHEN statusable_id = 0 THEN 0 ELSE 1 END, id
      SQL

      keep_id = status_ids.shift
      status_ids.each do |duplicate_id|
        merge_status!(source_status_id: duplicate_id, target_status_id: keep_id)
      end
    end
  end

  def duplicate_keys
    select_rows(<<~SQL)
      SELECT statusable_type, slug
      FROM statuses
      GROUP BY statusable_type, slug
      HAVING COUNT(*) > 1
    SQL
  end

  def merge_status!(source_status_id:, target_status_id:)
    merge_dispositions!(source_status_id: source_status_id, target_status_id: target_status_id)

    execute("UPDATE instagram_conversations SET status_id = #{target_status_id} WHERE status_id = #{source_status_id}")
    execute("UPDATE instagram_messages SET status_id = #{target_status_id} WHERE status_id = #{source_status_id}")
    execute("UPDATE status_transitions SET from_status_id = #{target_status_id} WHERE from_status_id = #{source_status_id}")
    execute("UPDATE status_transitions SET to_status_id = #{target_status_id} WHERE to_status_id = #{source_status_id}")

    execute("DELETE FROM statuses WHERE id = #{source_status_id}")
  end

  def merge_dispositions!(source_status_id:, target_status_id:)
    select_rows(<<~SQL).each do |disposition_id, slug|
      SELECT id, slug
      FROM dispositions
      WHERE status_id = #{source_status_id}
      ORDER BY id
    SQL
      target_disposition_id = select_value(<<~SQL)
        SELECT id
        FROM dispositions
        WHERE status_id = #{target_status_id}
          AND slug = #{quote(slug)}
        ORDER BY id
        LIMIT 1
      SQL

      if target_disposition_id.present?
        reassign_disposition_references!(
          source_disposition_id: disposition_id,
          target_disposition_id: target_disposition_id
        )
        execute("DELETE FROM dispositions WHERE id = #{disposition_id}")
      else
        execute <<~SQL
          UPDATE dispositions
          SET status_id = #{target_status_id},
              updated_at = NOW()
          WHERE id = #{disposition_id}
        SQL
      end
    end
  end

  def reassign_disposition_references!(source_disposition_id:, target_disposition_id:)
    execute("UPDATE instagram_conversations SET disposition_id = #{target_disposition_id} WHERE disposition_id = #{source_disposition_id}")
    execute("UPDATE instagram_messages SET disposition_id = #{target_disposition_id} WHERE disposition_id = #{source_disposition_id}")
    execute("UPDATE status_transitions SET from_disposition_id = #{target_disposition_id} WHERE from_disposition_id = #{source_disposition_id}")
    execute("UPDATE status_transitions SET to_disposition_id = #{target_disposition_id} WHERE to_disposition_id = #{source_disposition_id}")
  end

  def quoted_list(values)
    values.map { |value| quote(value) }.join(", ")
  end
end
