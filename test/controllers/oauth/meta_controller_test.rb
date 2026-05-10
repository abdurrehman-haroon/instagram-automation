require "test_helper"

module Oauth
  class MetaControllerTest < ActionDispatch::IntegrationTest
    FakeResponse = Struct.new(:parsed_response, :success_value, :message_value, keyword_init: true) do
      def success?
        success_value
      end

      def message
        message_value || "OK"
      end
    end

    test "callback persists instagram account context from oauth flow" do
      fake_graph = Object.new
      fake_graph.define_singleton_method(:get) do |path, query: {}|
        case path
        when "/me/accounts"
          { "data" => [{ "id" => "page-1", "access_token" => "page-token", "tasks" => ["MESSAGING"] }] }
        when "/page-1"
          { "instagram_business_account" => { "id" => "ig-1" } }
        else
          raise "unexpected graph path #{path}"
        end
      end

      token_responses = [
        FakeResponse.new(parsed_response: { "access_token" => "short-token" }, success_value: true),
        FakeResponse.new(parsed_response: { "access_token" => "long-token", "expires_in" => 3600 }, success_value: true)
      ]

      with_env(
        "META_APP_ID" => "app-id",
        "META_APP_SECRET" => "app-secret",
        "META_REDIRECT_URI" => "https://example.test/oauth/meta/callback"
      ) do
        get "/oauth/meta/start"
        state = Rack::Utils.parse_nested_query(URI.parse(response.location).query).fetch("state")

        HTTParty.stub(:get, ->(_url, query:) { token_responses.shift }) do
          MetaGraph::Client.stub(:new, fake_graph) do
            get "/oauth/meta/callback", params: { state: state, code: "oauth-code" }
          end
        end
      end

      assert_redirected_to root_path
      account = InstagramAccount.singleton.reload
      assert_equal "ig-1", account.ig_user_id
      assert_equal "page-1", account.facebook_page_id
      assert_equal "long-token", account.access_token
      assert_equal "page-token", account.page_access_token
    end

    test "callback rejects invalid oauth state" do
      get "/oauth/meta/callback", params: { state: "bad", code: "oauth-code" }

      assert_redirected_to root_path
      assert_equal "Invalid OAuth state", flash[:alert]
    end
  end
end
