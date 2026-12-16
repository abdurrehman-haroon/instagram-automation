require "test_helper"

module Oauth
  class MetaControllerTest < ActionDispatch::IntegrationTest
    test "start requires an admin login" do
      connected_account
      admin_user

      get "/oauth/meta/start"

      assert_redirected_to login_path
    end

    test "callback requires login and leaves the connected account untouched" do
      account = connected_account
      admin_user

      HTTParty.stub(:get, ->(*) { raise "Graph API should not be called" }) do
        get "/oauth/meta/callback", params: { state: "state", code: "attacker-code" }
      end

      assert_redirected_to login_path
      assert_equal "account-token", account.reload.access_token
    end

    test "connects with Unified Login and replaces the current connection" do
      sign_in_account.update!(ig_user_id: "ig-old", access_token: "old-token")

      calls = connect(accounts: [ "ig-1" ])

      assert_redirected_to admin_root_path
      assert_equal "Instagram account connected", flash[:notice]
      account = InstagramAccount.singleton.reload
      assert_equal %w[ig-1 meta-user-1 new-token], [ account.ig_user_id, account.meta_user_id, account.access_token ]
      assert_nil account.token_expires_at
      assert_equal "/ig-1/messages", account.messages_path
      assert_includes calls, [ :post, "/ig-1/subscribed_apps", { subscribed_fields: "messages,messaging_postbacks,message_reactions,comments" } ]
      assert_equal "oauth-code", calls.first.last[:code]
    end

    test "start sends people to the configured login" do
      sign_in_account
      with_oauth_env { get "/oauth/meta/start" }

      uri = URI.parse(response.location)
      query = Rack::Utils.parse_nested_query(uri.query)
      assert_equal "www.facebook.com/dialog/oauth", "#{uri.host}#{uri.path}"
      assert_equal({ "client_id" => "app-id", "config_id" => "config-1", "response_type" => "code" }, query.slice("client_id", "config_id", "response_type"))
      assert_not query.key?("scope")
    end

    test "start explains missing configuration" do
      sign_in_account
      with_oauth_env("META_LOGIN_CONFIG_ID" => nil) { get "/oauth/meta/start" }

      assert_redirected_to admin_instagram_settings_path
      assert_equal "Missing ENV vars: META_LOGIN_CONFIG_ID", flash[:alert]
    end

    test "keeps the connected account when several are shared, and refuses to guess otherwise" do
      account = sign_in_account
      current_id = account.ig_user_id

      connect(accounts: [ "ig-1", "ig-2" ])
      assert_includes flash[:alert], "More than one"
      assert_equal "account-token", account.reload.access_token

      connect(accounts: [ "ig-1", current_id ])
      assert_equal current_id, account.reload.ig_user_id
      assert_equal "new-token", account.access_token
    end

    test "nothing changes when no account is shared" do
      account = sign_in_account
      connect(accounts: [])

      assert_includes flash[:alert], "No Instagram account was shared"
      assert_equal "account-token", account.reload.access_token
    end

    test "warns when webhooks could not be subscribed" do
      sign_in_account
      connect(accounts: [ "ig-1" ], subscribe_error: true)

      assert_includes flash[:alert], "did not accept the webhook subscription"
      assert_equal "ig-1", InstagramAccount.singleton.ig_user_id
    end

    test "callback rejects missing state when no oauth flow was started" do
      account = sign_in_account

      HTTParty.stub(:get, ->(*) { raise "Graph API should not be called" }) do
        get "/oauth/meta/callback", params: { code: "attacker-code" }
      end

      assert_redirected_to admin_root_path
      assert_equal "Invalid OAuth state", flash[:alert]
      assert_equal "account-token", account.reload.access_token
    end

    test "callback rejects invalid oauth state" do
      sign_in_account

      get "/oauth/meta/callback", params: { state: "bad", code: "oauth-code" }

      assert_redirected_to admin_root_path
      assert_equal "Invalid OAuth state", flash[:alert]
    end

    test "the business login can't connect Instagram" do
      sign_in_account(owner_user)

      get "/oauth/meta/start"

      assert_redirected_to root_path
    end

    private

    def with_oauth_env(overrides = {}, &block)
      with_env({
        "META_APP_ID" => "app-id", "META_APP_SECRET" => "app-secret", "META_LOGIN_CONFIG_ID" => "config-1",
        "META_REDIRECT_URI" => "https://example.test/oauth/meta/callback"
      }.merge(overrides), &block)
    end

    def connect(accounts:, subscribe_error: false)
      calls = []
      client = Object.new
      client.define_singleton_method(:get) do |path, query: {}|
        calls << [ :get, path, query ]
        case path
        when "/oauth/access_token" then { "access_token" => "new-token", "token_type" => "bearer" }
        when "/me/assigned_instagram_accounts" then { "data" => accounts.map { |id| { "id" => id, "username" => "shop" } } }
        when "/me" then { "id" => "meta-user-1" }
        else raise "unexpected path #{path}"
        end
      end
      client.define_singleton_method(:post) do |path, body:|
        raise MetaGraph::Error, "not allowed" if subscribe_error

        calls << [ :post, path, body ]
        { "success" => true }
      end

      with_oauth_env do
        get "/oauth/meta/start"
        state = Rack::Utils.parse_nested_query(URI.parse(response.location).query).fetch("state")
        MetaGraph::Client.stub(:new, ->(**) { client }) do
          get "/oauth/meta/callback", params: { state: state, code: "oauth-code" }
        end
      end
      calls
    end
  end
end
