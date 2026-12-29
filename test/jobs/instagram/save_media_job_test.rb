require "test_helper"

module Instagram
  class SaveMediaJobTest < ActiveJob::TestCase
    PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==").freeze
    Response = Struct.new(:status) do
      def success? = status == 200
    end

    setup do
      @conversation = create_conversation!
      @message = create_dm!(@conversation, :customer, nil, payload: photo_payload("https://example.com/a.png"))
    end

    test "saves a copy of the photo once" do
      with_download(PNG) { 2.times { SaveMediaJob.perform_now(@message.id) } }

      photos = @message.reload.photos
      assert_equal 1, photos.count
      assert_equal "image/png", photos.first.content_type
      assert_equal PNG, photos.first.download
    end

    test "saves a voice note as audio, though Instagram sends it as a video file" do
      payload = { "message" => { "attachments" => [ { "type" => "audio", "payload" => { "url" => "https://example.com/voice.mp4" } } ] } }
      message = create_dm!(@conversation, :customer, nil, payload: payload)

      with_download("\0\0\0\x1Cftypisom\0\0\2\0isomiso2mp41".b) { SaveMediaJob.perform_now(message.id) }

      assert_equal "audio/mp4", message.reload.recording.content_type
    end

    test "saves a shared post's picture and the story a customer replied to, but not a customer's own story" do
      post = { "attachments" => [ { "type" => "ig_post", "payload" => { "url" => "https://example.com/post.png", "title" => "Red bag" } } ] }
      story = { "reply_to" => { "story" => { "id" => "1", "url" => "https://example.com/story.png" } } }
      mention = { "attachments" => [ { "type" => "story_mention", "payload" => { "url" => "https://example.com/theirs.png" } } ] }

      saved = [ post, story, mention ].map do |content|
        message = create_dm!(@conversation, :customer, nil, payload: { "message" => content })
        with_download(PNG) { SaveMediaJob.perform_now(message.id) }
        message.reload.shared_files.count
      end

      assert_equal [ 1, 1, 0 ], saved
    end

    test "a file that is not a photo is not saved" do
      with_download("<html><script>alert(1)</script></html>") { SaveMediaJob.perform_now(@message.id) }

      assert_not @message.reload.photos.attached?
      assert_no_enqueued_jobs(only: SaveMediaJob)
    end

    test "a link that doesn't answer is tried again" do
      with_download("", status: 500) { SaveMediaJob.perform_now(@message.id) }

      assert_not @message.reload.photos.attached?
      assert_enqueued_jobs(1, only: SaveMediaJob)
    end

    test "a photo from the customer or the team is saved when it arrives" do
      account = connected_account
      { "customer-9" => [ "customer-9", account.ig_user_id ], "team" => [ account.ig_user_id, "customer-9" ] }.each do |sender, (from, to)|
        message = { "mid" => "photo-#{sender}", "attachments" => [ { "type" => "image", "payload" => { "url" => "https://example.com/a.png" } } ] }
        message["is_echo"] = true if sender == "team"
        webhook = create_webhook!({ "sender" => { "id" => from }, "recipient" => { "id" => to }, "timestamp" => Time.current.to_i, "message" => message }, id: message["mid"])
        recorder = Dms::Recorder.new(account: account)

        assert_enqueued_jobs(1, only: SaveMediaJob) do
          sender == "team" ? recorder.record_echo!(webhook: webhook) : recorder.record_inbound!(webhook: webhook)
        end
      end
    end

    test "deleting the customer deletes the photo" do
      with_download(PNG) { SaveMediaJob.perform_now(@message.id) }
      blob = @message.reload.photos.first.blob

      perform_enqueued_jobs { @conversation.instagram_contact.reload.destroy! }

      assert_not ActiveStorage::Blob.exists?(blob.id)
      assert_not blob.service.exist?(blob.key)
    end

    private

    def photo_payload(url)
      { "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => url } } ] } }
    end

    def with_download(body, status: 200)
      get = lambda do |_url, &block|
        request = Struct.new(:options).new(Struct.new(:timeout, :on_data).new)
        block.call(request)
        request.options.on_data.call(body, body.bytesize)
        Response.new(status)
      end
      Faraday.stub(:get, get) { yield }
    end
  end
end
