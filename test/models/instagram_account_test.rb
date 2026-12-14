require "test_helper"
require Rails.root.join("db/migrate/20261214120000_encrypt_instagram_account_tokens")

class InstagramAccountTest < ActiveSupport::TestCase
  test "tokens are encrypted in the database" do
    account = connected_account
    account.update_columns(page_access_token: "fresh-page-token")

    assert_equal "account-token", account.reload.access_token
    assert_equal "fresh-page-token", account.page_access_token
    assert_no_match(/token/, stored(account).values.join)
  end

  test "migration encrypts tokens saved before encryption and can be undone" do
    account = connected_account
    InstagramAccount.connection.execute("UPDATE instagram_accounts SET access_token = 'old-token', page_access_token = NULL")
    assert_equal "old-token", account.reload.access_token

    EncryptInstagramAccountTokens.new.up
    assert_not_equal "old-token", stored(account)["access_token"]
    assert_nil stored(account)["page_access_token"]
    assert_equal "old-token", account.reload.access_token

    EncryptInstagramAccountTokens.new.down
    assert_equal "old-token", stored(account)["access_token"]
  end

  test "an old Facebook Login connection keeps sending through its Page until reconnected" do
    account = connected_account
    assert_equal [ "/#{account.ig_user_id}/messages", "account-token" ], [ account.messages_path, account.messaging_access_token ]
    assert_nil account.connection_warning

    account.update!(page_access_token: "page-token")
    assert_equal [ "/me/messages", "page-token" ], [ account.messages_path, account.messaging_access_token ]
    assert_includes account.connection_warning, "Reconnect to finish the move"
  end

  private

  def stored(account)
    InstagramAccount.connection.select_one("SELECT access_token, page_access_token FROM instagram_accounts WHERE id = #{account.id}")
  end
end
