class SingleAccountCleanupRemoveAccountRefsAndThreadId < ActiveRecord::Migration[8.0]
  def up
    remove_foreign_key :instagram_messages, :instagram_accounts if foreign_key_exists?(:instagram_messages, :instagram_accounts)
    remove_foreign_key :instagram_conversations, :instagram_accounts if foreign_key_exists?(:instagram_conversations, :instagram_accounts)
    remove_foreign_key :instagram_contacts, :instagram_accounts if foreign_key_exists?(:instagram_contacts, :instagram_accounts)

    remove_index :instagram_messages, name: "idx_instagram_messages_account_external_id" if index_name_exists?(:instagram_messages, "idx_instagram_messages_account_external_id")
    remove_index :instagram_messages, name: "index_instagram_messages_on_account_and_platform_id" if index_name_exists?(:instagram_messages, "index_instagram_messages_on_account_and_platform_id")
    remove_index :instagram_messages, :instagram_account_id if index_exists?(:instagram_messages, :instagram_account_id)

    remove_index :instagram_conversations, name: "index_instagram_conversations_on_account_and_contact" if index_name_exists?(:instagram_conversations, "index_instagram_conversations_on_account_and_contact")
    remove_index :instagram_conversations, :instagram_account_id if index_exists?(:instagram_conversations, :instagram_account_id)
    remove_index :instagram_conversations, :instagram_thread_id if index_exists?(:instagram_conversations, :instagram_thread_id)

    remove_index :instagram_contacts, name: "index_instagram_contacts_on_account_and_igsid" if index_name_exists?(:instagram_contacts, "index_instagram_contacts_on_account_and_igsid")
    remove_index :instagram_contacts, :instagram_account_id if index_exists?(:instagram_contacts, :instagram_account_id)

    remove_column :instagram_messages, :instagram_account_id if column_exists?(:instagram_messages, :instagram_account_id)
    remove_column :instagram_conversations, :instagram_account_id if column_exists?(:instagram_conversations, :instagram_account_id)
    remove_column :instagram_conversations, :instagram_thread_id if column_exists?(:instagram_conversations, :instagram_thread_id)
    remove_column :instagram_contacts, :instagram_account_id if column_exists?(:instagram_contacts, :instagram_account_id)

    ensure_unique_index!(
      :instagram_contacts,
      :ig_scoped_user_id,
      name: "index_instagram_contacts_on_ig_scoped_user_id"
    )
    ensure_unique_index!(
      :instagram_conversations,
      :instagram_contact_id,
      name: "index_instagram_conversations_on_instagram_contact_id"
    )

    ensure_unique_index!(
      :instagram_messages,
      :external_message_id,
      name: "idx_instagram_messages_external_id_unique",
      where: "external_message_id IS NOT NULL"
    )
    ensure_unique_index!(
      :instagram_messages,
      :platform_message_id,
      name: "idx_instagram_messages_platform_id_unique",
      where: "platform_message_id IS NOT NULL"
    )
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "single-account cleanup is irreversible"
  end

  private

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
end
