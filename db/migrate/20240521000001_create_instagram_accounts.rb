class CreateInstagramAccounts < ActiveRecord::Migration[8.0]
  def change
    create_table :instagram_accounts do |t|
      t.string :ig_user_id
      t.text :access_token
      t.datetime :token_expires_at

      t.timestamps
    end
  end
end
