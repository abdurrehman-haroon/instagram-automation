require "test_helper"

class ChatMediaControllerTest < ActionDispatch::IntegrationTest
  setup do
    @conversation = create_conversation!
    payload = { "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => "https://example.com/a.png" } } ] } }
    @message = create_dm!(@conversation, :customer, nil, payload: payload)
  end

  test "both chat pages show a saved photo instead of the words" do
    photo = save_photo
    { admin_user => admin_instagram_conversation_path(@conversation), owner_user => conversation_path(@conversation) }.each do |user, page|
      sign_in_account(user)
      get page
      assert_select "a[href=?] img[src=?]", chat_media_path(photo), chat_media_path(photo)
      assert_not_includes response.body, "sent a photo"

      get chat_media_path(photo)
      assert_response :success
      assert_equal "image/png", response.media_type
      assert_equal "photo bytes", response.body
      assert_includes response.headers["Cache-Control"], "private"
    end
  end

  test "a photo needs a login" do
    photo = save_photo
    admin_user

    get chat_media_path(photo)

    assert_redirected_to login_path
  end

  test "a photo not saved yet links to Instagram" do
    sign_in_account(owner_user)

    get conversation_path(@conversation)

    assert_select "a[href=?]", "https://example.com/a.png", text: "Open photo"
  end

  test "both chat pages play a voice note, which Safari asks for in parts" do
    payload = { "message" => { "attachments" => [ { "type" => "audio", "payload" => { "url" => "https://example.com/voice.mp4" } } ] } }
    message = create_dm!(@conversation, :customer, nil, payload: payload)
    message.update!(voice_transcript: "Do you deliver?")
    message.recording.attach(io: StringIO.new("0123456789"), filename: "voice_note", content_type: "audio/mp4", identify: false)

    { admin_user => admin_instagram_conversation_path(@conversation), owner_user => conversation_path(@conversation) }.each do |user, page|
      sign_in_account(user)
      get page
      assert_select "audio[src=?]", chat_media_path(message.recording.attachment)
      assert_includes response.body, "Do you deliver?"
    end

    get chat_media_path(message.recording.attachment), headers: { "Range" => "bytes=2-5" }
    assert_response :partial_content
    assert_equal "2345", response.body
    assert_equal "bytes 2-5/10", response.headers["Content-Range"]
    assert_equal "audio/mp4", response.media_type
  end

  private

  def save_photo
    @message.photos.attach(io: StringIO.new("photo bytes"), filename: "photo.png", content_type: "image/png", identify: false)
    @message.photos.first
  end
end
