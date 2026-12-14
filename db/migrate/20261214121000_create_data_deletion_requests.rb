class CreateDataDeletionRequests < ActiveRecord::Migration[8.0]
  def change
    add_column :instagram_accounts, :meta_user_id, :string

    create_table :data_deletion_requests do |t|
      t.string :confirmation_code, null: false, index: { unique: true }
      t.string :meta_user_id, null: false
      t.boolean :account_disconnected, null: false, default: false
      t.timestamps
    end
  end
end
