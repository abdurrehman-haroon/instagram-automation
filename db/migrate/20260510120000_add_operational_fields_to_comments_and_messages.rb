class AddOperationalFieldsToCommentsAndMessages < ActiveRecord::Migration[8.0]
  def change
    change_table :instagram_comments, bulk: true do |t|
      t.string :skip_reason
      t.text :error_message
      t.datetime :handoff_email_sent_at
    end

    add_index :instagram_comments, :skip_reason
    add_index :instagram_comments, :handoff_email_sent_at

    add_column :instagram_messages, :error_message, :text

    reversible do |dir|
      dir.up do
        backfill_instagram_comment_operational_fields
        backfill_instagram_message_error_messages
      end
    end
  end

  private

  def backfill_instagram_comment_operational_fields
    execute <<~SQL.squish
      UPDATE instagram_comments
      SET
        skip_reason = COALESCE(skip_reason, external_logs.payload->>'reason'),
        error_message = COALESCE(error_message, external_logs.payload->>'error'),
        handoff_email_sent_at = CASE
          WHEN handoff_email_sent_at IS NULL
            AND external_logs.payload->>'handoff_email_sent' = 'true'
          THEN instagram_comments.updated_at
          ELSE handoff_email_sent_at
        END
      FROM external_logs
      WHERE external_logs.loggable_type = 'InstagramComment'
        AND external_logs.loggable_id = instagram_comments.id
    SQL
  end

  def backfill_instagram_message_error_messages
    execute <<~SQL.squish
      UPDATE instagram_messages
      SET error_message = COALESCE(error_message, external_logs.payload->>'error')
      FROM external_logs
      WHERE external_logs.loggable_type = 'InstagramMessage'
        AND external_logs.loggable_id = instagram_messages.id
    SQL
  end
end
