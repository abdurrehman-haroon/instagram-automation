# External logs pointed at their record twice: through loggable and through an external_log_id column on the
# record. Only loggable is kept, so a new table can have logs without a column of its own.
# A kind lets one record have several logs, so a message's AI log moves onto the message itself and
# instagram_message_llm_metadata, which only existed to hold that second log, goes.
class LinkExternalLogsByLoggableOnly < ActiveRecord::Migration[8.1]
  TABLES = %i[incoming_webhooks instagram_comments instagram_contacts instagram_conversations instagram_messages].freeze

  def up
    add_column :external_logs, :kind, :string, null: false, default: "payload"
    remove_index :external_logs, name: "index_external_logs_on_loggable"

    execute <<~SQL
      UPDATE external_logs
      SET loggable_type = 'InstagramMessage', loggable_id = metadata.instagram_message_id, kind = 'llm'
      FROM instagram_message_llm_metadata metadata
      WHERE external_logs.loggable_type = 'InstagramMessageLlmMetadata' AND external_logs.loggable_id = metadata.id
    SQL
    execute "DELETE FROM external_logs WHERE loggable_type = 'InstagramMessageLlmMetadata'"

    add_index :external_logs, %i[loggable_type loggable_id kind], unique: true, name: "index_external_logs_on_loggable_and_kind"

    TABLES.each { |table| remove_reference table, :external_log, foreign_key: true, index: true }
    drop_table :instagram_message_llm_metadata
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
