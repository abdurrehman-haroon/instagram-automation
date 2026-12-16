require "test_helper"

class BusinessContentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
  end


  test "business content accepts valid array json" do
    patch admin_config_business_content_path, params: {
      instagram_account_business_content: {
        profile_json: {}.to_json,
        faq_entries_json: [ { title: "Delivery", answer: "DM us" } ].to_json,
        policy_entries_json: [].to_json
      }
    }

    assert_redirected_to admin_config_business_content_path
  end

  test "business content rejects non-array json" do
    patch admin_config_business_content_path, params: {
      instagram_account_business_content: {
        profile_json: {}.to_json,
        faq_entries_json: {}.to_json,
        policy_entries_json: [].to_json
      }
    }

    assert_response :unprocessable_entity
    assert_includes response.body, "Faq entries must be a JSON array"
  end
end
