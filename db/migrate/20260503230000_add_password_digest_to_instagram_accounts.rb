class AddPasswordDigestToInstagramAccounts < ActiveRecord::Migration[8.0]
  def change
    add_column :instagram_accounts, :password_digest, :string
  end
end
