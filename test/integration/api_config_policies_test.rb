require "test_helper"

class ApiConfigPoliciesTest < ActionDispatch::IntegrationTest
  test "prompt profile create and activate" do
    post "/api/config/prompt_profiles", params: {
      prompt_profile: {
        key: "default",
        version: 2,
        name: "Draft profile",
        profile: { max_context_messages: 12 }
      }
    }, as: :json

    assert_response :created
    body = JSON.parse(response.body)
    id = body.dig("data", "prompt_profile", "id")
    assert_equal false, body.dig("data", "prompt_profile", "is_active")

    post "/api/config/prompt_profiles/#{id}/activate", as: :json

    assert_response :ok
    activated = JSON.parse(response.body)
    assert_equal true, activated.dig("data", "prompt_profile", "is_active")
  end

  test "effective endpoint returns resolved policy payloads" do
    get "/api/config/effective", params: { flow_slug: "default_buyer_flow" }, as: :json

    assert_response :ok
    body = JSON.parse(response.body)
    payload = body.dig("data", "effective_config")
    assert payload.dig("prompt_profile", "data").is_a?(Hash)
    assert payload.dig("conversation_policy", "data").is_a?(Hash)
    assert payload.dig("messaging_policy", "data").is_a?(Hash)
  end
end
