class EncryptInstagramAccountTokens < ActiveRecord::Migration[8.0]
  class Account < ActiveRecord::Base
    self.table_name = "instagram_accounts"
    encrypts :access_token, :page_access_token
  end

  def up
    Account.find_each(&:encrypt)
  end

  def down
    Account.find_each(&:decrypt)
  end
end
