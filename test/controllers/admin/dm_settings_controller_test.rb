require "test_helper"

class DmSettingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
  end

  test "shows and saves the settings, with lists one per line" do
    get edit_admin_config_dm_settings_path
    assert_response :success
    assert_includes response.body, "openai/gpt-oss-120b"

    patch admin_config_dm_settings_path, params: { dm_setting: {
      send_replies: "0", ai_replies_per_hour: "30", ai_models: "groq:openai/gpt-oss-20b\n\ndeepinfra:openai/gpt-oss-120b\n",
      assistant_rules: "Reply in under 40 words."
    } }

    settings = DmSetting.current
    assert_not settings.send_replies
    assert_equal 30, settings.ai_replies_per_hour
    assert_equal %w[groq:openai/gpt-oss-20b deepinfra:openai/gpt-oss-120b], settings.ai_models
    assert_equal [ "Reply in under 40 words." ], settings.assistant_rules
  end

  test "rejects a model without its provider" do
    patch admin_config_dm_settings_path, params: { dm_setting: { vision_models: "qwen/qwen3.8-27b" } }

    assert_response :unprocessable_entity
    assert_includes response.body, "provider:model"
    assert_equal %w[deepinfra:Qwen/Qwen3-VL-30B-A3B-Instruct groq:qwen/qwen3.8-27b], DmSetting.current.reload.vision_models
  end

  test "rejects an empty model list" do
    patch admin_config_dm_settings_path, params: { dm_setting: { ai_models: "" } }

    assert_response :unprocessable_entity
  end
end
