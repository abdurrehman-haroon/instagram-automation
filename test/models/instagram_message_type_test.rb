require "test_helper"
require "rake"

class InstagramMessageTypeTest < ActiveSupport::TestCase
  test "each kind of Instagram message gets its type, and the first that applies wins" do
    audio = { "type" => "audio", "payload" => { "url" => "https://cdn.example.com/a.mp4" } }
    {
      { "text" => "hello" } => "text",
      { "text" => "https://www.example.co.uk/item" } => "text",
      { "text" => "Lahore", "quick_reply" => { "payload" => "btn:1" } } => "button_tap",
      { "attachments" => [ audio ] } => "voice_note",
      { "text" => "this one", "attachments" => [ { "type" => "image" } ] } => "image",
      { "attachments" => [ { "type" => "video" } ] } => "video",
      { "text" => "price?", "reply_to" => { "story" => { "id" => "s1" } } } => "story_reply",
      { "attachments" => [ { "type" => "story_mention" } ] } => "story_mention",
      { "attachments" => [ { "type" => "ig_reel" } ] } => "shared_post",
      { "attachments" => [ { "type" => "share" } ] } => "shared_post",
      { "text" => "price?", "referral" => { "source" => "ADS", "ad_id" => "ad-1" } } => "ad_reply",
      { "attachments" => [ { "type" => "file" } ] } => "file",
      { "attachments" => [ { "type" => "sticker" } ] } => "other",
      { "is_unsupported" => true } => "other",
      nil => "text"
    }.each do |message, type|
      assert_equal type, InstagramMessage.type_for(message), message.inspect
    end
  end

  test "incoming messages and the team's own messages are saved with their type" do
    connected_account
    audio = { "type" => "audio", "payload" => { "url" => "https://cdn.example.com/a.mp4" } }
    voice = create_webhook!({ "sender" => { "id" => "customer-1" }, "recipient" => { "id" => "business-1" },
      "timestamp" => Time.current.to_i * 1000, "message" => { "mid" => "mid-voice", "attachments" => [ audio ] } })
    photo = create_webhook!({ "sender" => { "id" => "business-1" }, "recipient" => { "id" => "customer-1" },
      "timestamp" => Time.current.to_i * 1000, "message" => { "mid" => "mid-photo", "is_echo" => true, "attachments" => [ { "type" => "image" } ] } })

    assert_equal "voice_note", Dms::Recorder.new.record_inbound!(webhook: voice).message_type
    assert_equal "image", Dms::Recorder.new.record_echo!(webhook: photo).message_type
  end

  test "the backfill sets the type of older messages and leaves text alone" do
    connected_account
    conversation = InstagramConversation.create!(instagram_contact: InstagramContact.create!(ig_scoped_user_id: "backfill-user"))
    voice = create_dm!(conversation, :customer, nil, payload: { "message" => { "attachments" => [ { "type" => "audio" } ] } })
    text = create_dm!(conversation, :customer, "hi", payload: { "message" => { "text" => "hi" } })

    Rails.application.load_tasks unless Rake::Task.task_defined?("messages:backfill_types")
    assert_output(/Updated 1 messages/) { Rake::Task["messages:backfill_types"].execute }

    assert_equal "voice_note", voice.reload.message_type
    assert_equal "text", text.reload.message_type
  end
end
