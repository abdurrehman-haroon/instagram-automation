class AddPageAccessTokenToInstagramAccounts < ActiveRecord::Migration[8.0]
  def change
    add_column :instagram_accounts, :facebook_page_id, :string
    add_column :instagram_accounts, :page_access_token, :text

    add_index :instagram_accounts, :facebook_page_id
  end
end
