require "test_helper"

class QuickRepliesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
  end

  test "lists, adds, edits and switches buttons off" do
    post admin_config_quick_replies_path, params: { dm_quick_reply: {
      moment: "ask_city", action: "set_city", value: "Quetta", position: 7, active: "1",
      titles: { english: "Quetta", roman_urdu: "", urdu: "کوئٹہ" }, reply_texts: { english: "" }
    } }
    button = DmQuickReply.find_by!(value: "Quetta")
    assert_equal({ "english" => "Quetta", "urdu" => "کوئٹہ" }, button.titles)
    assert_equal({}, button.reply_texts)

    get admin_config_quick_replies_path
    assert_response :success
    assert_includes response.body, "Quetta / کوئٹہ"

    patch admin_config_quick_reply_path(button), params: { dm_quick_reply: { active: "0", titles: { english: "Quetta city" } } }
    assert_not button.reload.active
    assert_equal "Quetta city", button.title_for("english")

    post toggle_all_admin_config_quick_replies_path
    assert_not DmSetting.current.quick_replies_enabled
  end

  test "shows the errors for a label that is too long" do
    post admin_config_quick_replies_path, params: { dm_quick_reply: { moment: "ask_city", action: "ask_ai", titles: { english: "x" * 21 } } }

    assert_response :unprocessable_entity
    assert_includes response.body, "longer than 20"
  end
end
