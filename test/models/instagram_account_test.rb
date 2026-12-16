require "test_helper"

class InstagramAccountTest < ActiveSupport::TestCase
  test "the access token is encrypted in the database" do
    account = connected_account

    assert_equal "account-token", account.reload.access_token
    stored = InstagramAccount.connection.select_value("SELECT access_token FROM instagram_accounts WHERE id = #{account.id}")
    assert_no_match(/token/, stored)
  end

  test "replies are sent through the Instagram account" do
    account = connected_account

    assert_equal "/#{account.ig_user_id}/messages", account.messages_path
    assert_nil account.connection_warning
  end
end
