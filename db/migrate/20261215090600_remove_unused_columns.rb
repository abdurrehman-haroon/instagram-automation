# Nothing writes or reads these.
class RemoveUnusedColumns < ActiveRecord::Migration[8.1]
  def up
    remove_column :instagram_contacts, :profile_picture_url
    remove_column :instagram_messages, :read_at
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
