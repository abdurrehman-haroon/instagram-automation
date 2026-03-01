require "test_helper"

class ApiInstagramContactsTest < ActionDispatch::IntegrationTest
  test "index returns success envelope" do
    InstagramContact.create!(ig_scoped_user_id: "user_123")

    get "/api/instagram_contacts"

    assert_response :ok
    body = JSON.parse(response.body)
    assert_equal true, body["success"]
    assert_equal "Success", body["message"]
    assert body["data"]["instagram_contacts"].is_a?(Array)
  end

  test "create returns validation error envelope" do
    post "/api/instagram_contacts", params: {
      instagram_contact: {
        ig_scoped_user_id: ""
      }
    }, as: :json

    assert_response :unprocessable_entity
    body = JSON.parse(response.body)
    assert_equal false, body["success"]
    assert_equal "Validation failed", body["message"]
    assert_equal "VALIDATION_FAILED", body["error_code"]
    assert body["errors"].any?
  end

  test "create returns parameter missing envelope" do
    post "/api/instagram_contacts", params: {}, as: :json

    assert_response :bad_request
    body = JSON.parse(response.body)
    assert_equal false, body["success"]
    assert_equal "Missing required parameter", body["message"]
    assert_equal "PARAMETER_MISSING", body["error_code"]
  end
end

