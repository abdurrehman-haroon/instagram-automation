require "test_helper"

module Meta
  class DataDeletionControllerTest < ActionDispatch::IntegrationTest
    include ActionMailer::TestHelper

    SECRET = "test-app-secret".freeze

    test "requires signed request" do
      post "/meta/data_deletion"

      assert_response :bad_request
      assert_equal "signed_request is required", JSON.parse(response.body).fetch("error")
    end

    test "rejects requests that Meta did not sign" do
      account = connected_account
      account.update!(meta_user_id: "meta-user-1")
      forged = signed_request({ user_id: "meta-user-1" }, secret: "wrong-secret")

      [ forged, "signed.payload", "nodot", "%%%.%%%" ].each do |value|
        request_deletion(value)
        assert_response :bad_request
      end

      assert_equal 0, DataDeletionRequest.count
      assert account.reload.connected?
    end

    test "rejects everything when no app secret is configured" do
      with_env("META_APP_SECRET" => nil) do
        post "/meta/data_deletion", params: { signed_request: signed_request({ user_id: "meta-user-1" }, secret: "") }
      end

      assert_response :bad_request
    end

    test "disconnects the account when the person who connected it asks" do
      account = connected_account
      account.update!(meta_user_id: "meta-user-1", page_access_token: "page-token")
      contact = InstagramContact.create!(ig_scoped_user_id: "customer-1")

      perform_enqueued_jobs { request_deletion(signed_request({ user_id: "meta-user-1" })) }

      assert_response :success
      account.reload
      assert_not account.connected?
      assert_nil account.page_access_token
      assert account.authenticate("password123")
      assert InstagramContact.exists?(contact.id)
      assert_includes ActionMailer::Base.deliveries.last.body.to_s, "has been disconnected"

      get JSON.parse(response.body).fetch("url")
      assert_response :success
      assert_includes response.body, "has been disconnected"
    end

    test "records an unmatched request without touching the account" do
      account = connected_account

      perform_enqueued_jobs { request_deletion(signed_request({ user_id: "someone-else" })) }

      assert_response :success
      code = JSON.parse(response.body).fetch("confirmation_code")
      assert_equal "someone-else", DataDeletionRequest.find_by!(confirmation_code: code).meta_user_id
      assert account.reload.connected?
      assert_includes ActionMailer::Base.deliveries.last.body.to_s, "nothing was changed"
    end

    private

    def request_deletion(value)
      with_env("META_APP_SECRET" => SECRET) { post "/meta/data_deletion", params: { signed_request: value } }
    end

    def signed_request(payload, secret: SECRET)
      encoded = Base64.urlsafe_encode64(payload.to_json, padding: false)
      signature = OpenSSL::HMAC.digest("SHA256", secret, encoded)
      "#{Base64.urlsafe_encode64(signature, padding: false)}.#{encoded}"
    end
  end
end
