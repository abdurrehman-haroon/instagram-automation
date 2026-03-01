class RemoveDefaultAndFinalFromStatuses < ActiveRecord::Migration[8.0]
  def up
    remove_column :statuses, :is_default, :boolean if column_exists?(:statuses, :is_default)
    remove_column :statuses, :is_final, :boolean if column_exists?(:statuses, :is_final)
  end

  def down
    add_column :statuses, :is_default, :boolean, null: false, default: false unless column_exists?(:statuses, :is_default)
    add_column :statuses, :is_final, :boolean, null: false, default: false unless column_exists?(:statuses, :is_final)
  end
end
