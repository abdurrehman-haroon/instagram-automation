require "test_helper"

module Instagram
  class WebhookControllerTest < ActionDispatch::IntegrationTest
    include ActiveJob::TestHelper

    setup do
      clear_enqueued_jobs
    end

    test "verifies webhook challenge with matching verify token" do
      with_env("META_WEBHOOK_VERIFY_TOKEN" => "verify-me") do
        get "/webhooks/meta/instagram", params: {
          "hub.mode" => "subscribe",
          "hub.verify_token" => "verify-me",
          "hub.challenge" => "challenge-123"
        }
      end

      assert_response :success
      assert_equal "challenge-123", response.body
    end

    test "rejects webhook challenge with mismatched verify token" do
      with_env("META_WEBHOOK_VERIFY_TOKEN" => "verify-me") do
        get "/webhooks/meta/instagram", params: {
          "hub.mode" => "subscribe",
          "hub.verify_token" => "wrong",
          "hub.challenge" => "challenge-123"
        }
      end

      assert_response :forbidden
    end

    test "rejects missing signature when enforced" do
      with_env("META_WEBHOOK_APP_SECRET" => "secret") do
        post_webhook(payload)
      end

      assert_response :unauthorized
    end

    test "rejects blank app secrets when enforced" do
      with_env("META_WEBHOOK_APP_SECRET" => nil, "META_APP_SECRET" => nil) do
        post_webhook(payload, signature: "sha256=abc")
      end

      assert_response :unauthorized
    end

    test "rejects invalid signature when enforced" do
      with_env("META_WEBHOOK_APP_SECRET" => "secret") do
        post_webhook(payload, signature: "sha256=bad")
      end

      assert_response :unauthorized
    end

    test "accepts oauth app secret for webhook signatures" do
      body = JSON.generate(payload)
      signature = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", "oauth-secret", body)

      with_env("META_APP_SECRET" => "oauth-secret", "META_WEBHOOK_APP_SECRET" => "webhook-secret") do
        post "/webhooks/meta/instagram", params: body, headers: json_headers.merge("X-Hub-Signature-256" => signature)
      end

      assert_response :success
      assert_equal "EVENT_RECEIVED", response.body
    end

    test "accepts webhook app secret for webhook signatures" do
      body = JSON.generate(payload)
      signature = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", "secret", body)

      with_env("META_WEBHOOK_APP_SECRET" => "secret") do
        post "/webhooks/meta/instagram", params: body, headers: json_headers.merge("X-Hub-Signature-256" => signature)
      end

      assert_response :success
      assert_equal "EVENT_RECEIVED", response.body
    end

    test "accepts legacy sha1 webhook signature" do
      body = JSON.generate(payload)
      signature = "sha1=" + OpenSSL::HMAC.hexdigest("SHA1", "secret", body)

      with_env("META_WEBHOOK_APP_SECRET" => "secret") do
        post "/webhooks/meta/instagram", params: body, headers: json_headers.merge("X-Hub-Signature" => signature)
      end

      assert_response :success
      assert_equal "EVENT_RECEIVED", response.body
    end

    test "normalizes dm webhook and enqueues message job" do
      data = {
        object: "instagram",
        entry: [
          {
            id: "entry-1",
            messaging: [
              {
                sender: { id: "customer-1" },
                recipient: { id: "business-1" },
                timestamp: (Time.current.to_f * 1000).to_i,
                message: { mid: "mid-normalized-1", text: "hello" }
              }
            ]
          }
        ]
      }

      with_env("META_WEBHOOK_APP_SECRET" => "secret") do
        assert_enqueued_with(job: Instagram::ProcessIncomingMessageJob) do
          post_signed_webhook(data, secret: "secret")
        end
      end

      assert_response :success
      webhook = IncomingWebhook.find_by!(message_id: "mid-normalized-1")
      assert webhook.message_event?
      assert_equal "hello", webhook.message_payload.fetch("text")
    end

    test "normalizes comment webhook and enqueues comment job" do
      data = {
        object: "instagram",
        entry: [
          {
            id: "entry-1",
            changes: [
              {
                field: "comments",
                value: {
                  id: "comment-normalized-1",
                  text: "price?",
                  from: { id: "commenter-1", username: "buyer" },
                  media: { id: "media-1" }
                }
              }
            ]
          }
        ]
      }

      with_env("META_WEBHOOK_APP_SECRET" => "secret") do
        assert_enqueued_with(job: Instagram::ProcessIncomingCommentJob) do
          post_signed_webhook(data, secret: "secret")
        end
      end

      assert_response :success
      webhook = IncomingWebhook.find_by!(message_id: "comment-normalized-1")
      assert webhook.comment_event?
      assert_equal "price?", webhook.comment_payload.fetch("text")
    end

    test "button taps and reactions are processed" do
      events = [
        { "sender" => { "id" => "u1" }, "postback" => { "mid" => "tap-1", "title" => "Order" } },
        { "sender" => { "id" => "u1" }, "reaction" => { "mid" => "m1", "action" => "react", "emoji" => "❤️" } }
      ]
      body = { object: "instagram", entry: [ { id: "entry-1", messaging: events } ] }.to_json

      with_env("META_WEBHOOK_APP_SECRET" => "secret") do
        post "/webhooks/meta/instagram", params: body, headers: {
          "CONTENT_TYPE" => "application/json",
          "X-Hub-Signature-256" => "sha256=#{OpenSSL::HMAC.hexdigest("SHA256", "secret", body)}"
        }
      end

      assert_response :success
      assert_enqueued_with(job: ProcessIncomingMessageJob, args: [ IncomingWebhook.find_by!(event_type: "postback").id ])
      assert_enqueued_with(job: ProcessReactionJob, args: [ IncomingWebhook.find_by!(event_type: "reaction").id ])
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

    def post_signed_webhook(data, secret:)
      body = JSON.generate(data)
      signature = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, body)
      post "/webhooks/meta/instagram", params: body, headers: json_headers.merge("X-Hub-Signature-256" => signature)
    end

    def json_headers
      { "CONTENT_TYPE" => "application/json" }
    end
  end
end
