require "test_helper"
require_relative "../services/instagram/shared_media_test"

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

  test "both chat pages show a shared post, and a reel with its link and Instagram's player" do
    post = create_dm!(@conversation, :customer, nil, payload: { "message" => { "attachments" => [
      { "type" => "ig_post", "payload" => { "url" => "https://example.com/post.png", "title" => "Red leather bag" } } ] } })
    post.shared_files.attach(io: StringIO.new("post bytes"), filename: "shared", content_type: "image/png", identify: false)
    create_dm!(@conversation, :human, nil, payload: { "message" => { "attachments" => [
      { "type" => "ig_reel", "payload" => { "url" => "https://www.instagram.com/reel/AbC-123_x/", "title" => "New arrivals" } } ] } })

    { admin_user => admin_instagram_conversation_path(@conversation), owner_user => conversation_path(@conversation) }.each do |user, page|
      sign_in_account(user)
      get page
      assert_select "img[src=?]", chat_media_path(post.shared_files.first)
      assert_includes response.body, "Red leather bag"
      assert_select "a[href=?]", "https://www.instagram.com/reel/AbC-123_x/"
      assert_select "iframe[src=?]", "https://www.instagram.com/reel/AbC-123_x/embed/"
    end
  end

  test "both chat pages open with every kind of message in the chat, saved or not" do
    attachments = Instagram::SharedMediaTest::KINDS.values.map(&:first)
    messages = attachments.map { |attachment| { "attachments" => [ attachment ] } }
    messages << { "is_unsupported" => true } << { "reply_to" => { "story" => { "url" => "https://example.com/story" } } }
    messages.each { |message| create_dm!(@conversation, :customer, nil, payload: { "message" => message }) }

    { admin_user => admin_instagram_conversation_path(@conversation), owner_user => conversation_path(@conversation) }.each do |user, page|
      sign_in_account(user)
      get page
      assert_response :success
      labels = Instagram::SharedMediaTest::KINDS.values.filter_map(&:second)
      [ *labels, "Replied to a story", "something Instagram only shows in its own app" ].each { |label| assert_includes response.body, label }
    end
  end

  test "a file is downloaded, never opened in the site" do
    @message.shared_files.attach(io: StringIO.new("%PDF-1.4"), filename: "shared", content_type: "application/pdf", identify: false)
    sign_in_account(owner_user)

    get chat_media_path(@message.shared_files.first)

    assert_match(/\Aattachment/, response.headers["Content-Disposition"])
  end

  private

  def save_photo
    @message.photos.attach(io: StringIO.new("photo bytes"), filename: "photo.png", content_type: "image/png", identify: false)
    @message.photos.first
  end
end
