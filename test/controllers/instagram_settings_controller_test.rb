require "test_helper"

class InstagramSettingsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_account.update!(page_access_token: "page-token") }

  test "a token pasted from the Meta dashboard connects the account" do
    posts = paste(" dashboard-token ", "data" => [ { "id" => "ig-1" } ])

    assert_redirected_to instagram_settings_path
    assert_equal "Instagram account connected", flash[:notice]
    account = InstagramAccount.singleton
    assert_equal %w[ig-1 dashboard-token], [ account.ig_user_id, account.access_token ]
    assert_not account.legacy_connection?
    assert_equal [ "/ig-1/subscribed_apps" ], posts
    follow_redirect!
    assert_not_includes response.body, "dashboard-token"
  end

  test "a bad token leaves the current connection alone" do
    paste("bad", nil)
    assert_includes flash[:alert], "Could not connect: Invalid OAuth access token"

    paste("", nil)
    assert_includes flash[:alert], "Paste an access token"
    assert_equal "page-token", InstagramAccount.singleton.page_access_token
  end

  test "connecting requires login" do
    reset!
    patch instagram_settings_path, params: { access_token: "x" }

    assert_redirected_to login_path
    assert_equal "account-token", InstagramAccount.singleton.access_token
  end

  private

  def paste(token, accounts)
    posts = []
    client = Object.new
    client.define_singleton_method(:get) do |path, query: {}|
      raise MetaGraph::Error, "Invalid OAuth access token" unless accounts

      path == "/me" ? { "id" => "system-user-1" } : accounts
    end
    client.define_singleton_method(:post) { |path, body:| posts << path }
    MetaGraph::Client.stub(:new, ->(**) { client }) { patch instagram_settings_path, params: { access_token: token } }
    posts
  end
end
