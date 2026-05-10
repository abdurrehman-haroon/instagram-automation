require "test_helper"

class ConfigJsonParsingTest < ActionDispatch::IntegrationTest
  setup do
    @account = sign_in_account
  end

  test "messaging policy accepts valid object json" do
    post config_messaging_policies_path, params: {
      messaging_policy: {
        key: "parser-policy-#{SecureRandom.hex(4)}",
        version: 1,
        name: "Parser policy",
        policy_json: { default_send_mode: "dry_run" }.to_json
      }
    }

    assert_redirected_to config_messaging_policies_path
  end

  test "messaging policy rejects non-object json" do
    post config_messaging_policies_path, params: {
      messaging_policy: {
        key: "parser-policy-#{SecureRandom.hex(4)}",
        version: 1,
        name: "Parser policy",
        policy_json: [].to_json
      }
    }

    assert_response :unprocessable_entity
    assert_includes response.body, "Policy must be a JSON object"
  end

  test "business content accepts valid array json" do
    patch config_business_content_path, params: {
      instagram_account_business_content: {
        profile_json: {}.to_json,
        faq_entries_json: [{ title: "Delivery", answer: "DM us" }].to_json,
        policy_entries_json: [].to_json
      }
    }

    assert_redirected_to config_business_content_path
  end

  test "business content rejects non-array json" do
    patch config_business_content_path, params: {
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
