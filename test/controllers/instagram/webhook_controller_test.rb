require "test_helper"

module Instagram
  class WebhookControllerTest < ActionDispatch::IntegrationTest
    test "rejects missing signature when enforced" do
      with_env("META_ENFORCE_WEBHOOK_SIGNATURE" => "true", "META_APP_SECRET" => "secret", "META_DISABLE_WEBHOOK_SIGNATURE_VERIFICATION" => nil) do
        post_webhook(payload)
      end

      assert_response :unauthorized
    end

    test "rejects blank app secret when enforced" do
      with_env("META_ENFORCE_WEBHOOK_SIGNATURE" => "true", "META_APP_SECRET" => nil, "META_DISABLE_WEBHOOK_SIGNATURE_VERIFICATION" => nil) do
        post_webhook(payload, signature: "sha256=abc")
      end

      assert_response :unauthorized
    end

    test "rejects invalid signature when enforced" do
      with_env("META_ENFORCE_WEBHOOK_SIGNATURE" => "true", "META_APP_SECRET" => "secret", "META_DISABLE_WEBHOOK_SIGNATURE_VERIFICATION" => nil) do
        post_webhook(payload, signature: "sha256=bad")
      end

      assert_response :unauthorized
    end

    test "accepts valid signature when enforced" do
      body = JSON.generate(payload)
      signature = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", "secret", body)

      with_env("META_ENFORCE_WEBHOOK_SIGNATURE" => "true", "META_APP_SECRET" => "secret", "META_DISABLE_WEBHOOK_SIGNATURE_VERIFICATION" => nil) do
        post "/webhooks/meta/instagram", params: body, headers: json_headers.merge("X-Hub-Signature-256" => signature)
      end

      assert_response :success
      assert_equal "EVENT_RECEIVED", response.body
    end

    test "explicit bypass accepts missing signature" do
      with_env("META_ENFORCE_WEBHOOK_SIGNATURE" => "true", "META_APP_SECRET" => nil, "META_DISABLE_WEBHOOK_SIGNATURE_VERIFICATION" => "true") do
        post_webhook(payload)
      end

      assert_response :success
    end

    private

    def payload
      { object: "instagram", entry: [] }
    end

    def post_webhook(data, signature: nil)
      headers = json_headers
      headers["X-Hub-Signature-256"] = signature if signature
      post "/webhooks/meta/instagram", params: JSON.generate(data), headers: headers
    end

    def json_headers
      { "CONTENT_TYPE" => "application/json" }
    end
  end
end
