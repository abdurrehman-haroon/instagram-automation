require "test_helper"

class LegalControllerTest < ActionDispatch::IntegrationTest
  test "privacy is public" do
    get "/privacy"
    assert_response :success
  end

  test "terms is public" do
    get "/terms"
    assert_response :success
  end

  test "data deletion instructions are public" do
    get "/data-deletion"
    assert_response :success
  end

  test "permission usage requires admin auth" do
    get "/admin/permission-usage"
    assert_response :redirect
  end
end
