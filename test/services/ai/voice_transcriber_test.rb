require "test_helper"

module Ai
  class VoiceTranscriberTest < ActiveSupport::TestCase
    AUDIO_URL = "https://cdn.example.com/voice.mp4".freeze

    setup do
      connected_account
      @conversation = create_conversation!
      @message = create_dm!(@conversation, :customer, nil, payload: voice_payload)
      DmSetting.current.update!(voice_models: %w[groq:whisper-large-v3-turbo groq:whisper-large-v3])
    end

    teardown do
      Sidekiq.redis { |redis| redis.call("DEL", *DmSetting.current.voice_models.map { |model| ModelLimits::KEY_PREFIX + model }) }
    end

    test "saves what the customer said and which model heard it" do
      transcribe_with(fake_client { |_model| { "text" => " mera number  03000000000 hai " } })

      @message.reload
      assert_equal "mera number 03000000000 hai", @message.voice_transcript
      assert_equal "mera number 03000000000 hai", @message.customer_text
      assert_equal({ "status" => "transcribed", "model" => "groq:whisper-large-v3-turbo", "error" => nil }, @message.payload["voice_note"])
    end

    test "Urdu that Whisper wrote in Hindi script is heard again as Urdu" do
      languages = []
      client = fake_client do |_model, language|
        languages << language
        { "text" => language == "ur" ? "مجھے یہ بیگ چاہیے" : "मुझे ये बैग चाहिए" }
      end

      transcribe_with(client)

      assert_equal [ nil, "ur" ], languages
      assert_equal "مجھے یہ بیگ چاہیے", @message.reload.voice_transcript
    end

    test "a model that keeps Urdu in Hindi script leaves it to the next model" do
      client = fake_client do |model, _language|
        { "text" => model == "whisper-large-v3-turbo" ? "मुझे ये बैग चाहिए" : "مجھے یہ بیگ چاہیے" }
      end

      transcribe_with(client)

      assert_equal "مجھے یہ بیگ چاہیے", @message.reload.voice_transcript
      assert_equal "groq:whisper-large-v3", @message.payload.dig("voice_note", "model")
    end

    test "uses the next model while the first is rate-limited" do
      limit = Faraday::TooManyRequestsError.new("busy", { status: 429, headers: { "retry-after" => "30" } })
      client = fake_client { |model| model == "whisper-large-v3-turbo" ? raise(limit) : { "text" => "Lahore se" } }

      transcribe_with(client)

      assert_equal "Lahore se", @message.reload.voice_transcript
      assert_equal "groq:whisper-large-v3", @message.payload.dig("voice_note", "model")
      assert_not ModelLimits.available?("groq:whisper-large-v3-turbo")
    end

    test "skips a file over the size limit without calling Whisper" do
      DmSetting.current.update!(voice_note_max_megabytes: 1)

      transcribe_with(fake_client { flunk "no transcription expected" }, bytes: "a" * 2.megabytes)

      assert_nil @message.reload.voice_transcript
      assert_equal "too_large", @message.payload.dig("voice_note", "status")
    end

    test "does nothing but note it when voice notes are turned off" do
      DmSetting.current.update!(voice_notes_enabled: false)

      Faraday.stub(:get, ->(*) { flunk "no download expected" }) do
        VoiceTranscriber.new(client: fake_client { flunk "no transcription expected" }).call(@message)
      end

      assert_equal "disabled", @message.reload.payload.dig("voice_note", "status")
    end

    test "records a failure instead of raising" do
      transcribe_with(fake_client { raise Faraday::BadRequestError.new("bad audio", { status: 400 }) })

      @message.reload
      assert_nil @message.voice_transcript
      assert_equal "failed", @message.payload.dig("voice_note", "status")
      assert_includes @message.payload.dig("voice_note", "error"), "bad audio"
    end

    test "a provider that is down is skipped for the next model" do
      client = fake_client { |model| model == "whisper-large-v3-turbo" ? raise(Faraday::ConnectionFailed, "down") : { "text" => "Lahore se" } }

      transcribe_with(client)

      assert_equal "groq:whisper-large-v3", @message.reload.payload.dig("voice_note", "model")
    end

    test "leaves text messages and heard voice notes alone" do
      text = create_dm!(@conversation, :customer, "hello")
      @message.update!(voice_transcript: "already heard")

      Faraday.stub(:get, ->(*) { flunk "no download expected" }) do
        VoiceTranscriber.new(client: fake_client { flunk "no transcription expected" }).tap do |transcriber|
          transcriber.call(text)
          transcriber.call(@message)
        end
      end

      assert_nil text.reload.payload["voice_note"]
      assert_equal "already heard", @message.reload.voice_transcript
    end

    private

    def voice_payload
      { "message" => { "attachments" => [ { "type" => "audio", "payload" => { "url" => AUDIO_URL } } ] } }
    end

    def transcribe_with(client, bytes: "audio bytes")
      Faraday.stub(:get, lambda { |url, &block|
        assert_equal AUDIO_URL, url
        options = Struct.new(:timeout, :on_data).new
        block.call(Struct.new(:options).new(options))
        options.on_data.call(bytes, bytes.bytesize)
      }) do
        with_env("GROQ_API_KEY" => "test", "DEEPINFRA_API_KEY" => nil) { VoiceTranscriber.new(client: client).call(@message) }
      end
    end

    # A client whose transcription answers with the block's result for each model.
    def fake_client(&answer)
      audio = Object.new
      audio.define_singleton_method(:transcribe) { |parameters:| answer.call(parameters[:model], parameters[:language]) }
      Struct.new(:audio).new(audio)
    end
  end
end
