module Ai
  # Turns a customer's voice note into text with Groq's Whisper models, trying the next one while one is rate-limited.
  # Never raises: when it fails, the AI is told a voice note could not be heard and asks the customer to type.
  class VoiceTranscriber
    HINDI_SCRIPT = /\p{Devanagari}/
    def initialize(settings: DmSetting.current, client: nil)
      @settings = settings
      @client = client
    end

    def call(message)
      return if message.audio_url.blank? || message.voice_transcript.present?
      return record(message, status: "disabled") unless settings.voice_notes_enabled

      audio = download(message.audio_url)
      return record(message, status: "too_large") if audio.nil?

      transcribe(message, audio)
    rescue StandardError => e
      Rails.logger.warn("voice_transcriber.failed message_id=#{message.id} error=#{e.class}: #{e.message}")
      record(message, status: "failed", error: "#{e.class}: #{e.message}".truncate(200))
    ensure
      audio&.close!
    end

    private

    attr_reader :settings

    def transcribe(message, audio)
      models = settings.voice_models.select { |model| Ai::ModelLimits.available?(model) }
      return record(message, status: "failed", error: "every voice model is rate-limited") if models.empty?

      models.each do |model|
        text = transcription(audio, model: model)
        # Spoken Urdu and Hindi sound alike, and Whisper sometimes writes Urdu in Hindi script. Our customers
        # never write Hindi, so that is heard again as Urdu. Urdu is not set from the start: it garbles English.
        text = transcription(audio, model: model, language: "ur") if text.match?(HINDI_SCRIPT)
        return record(message, status: "transcribed", model: model, transcript: text.presence)
      rescue Faraday::TooManyRequestsError => e
        Ai::ModelLimits.limited!(model, e)
      end

      record(message, status: "failed", error: "every voice model is rate-limited")
    end

    # Instagram's link expires, so the file is fetched straight away. nil when it is too big.
    def download(url)
      limit = settings.voice_note_max_megabytes.megabytes
      file = Tempfile.new([ "voice_note", ".mp4" ], binmode: true)
      Faraday.get(url) do |request|
        request.options.timeout = 20
        request.options.on_data = proc do |chunk, received|
          raise FileTooLarge if received > limit

          file.write(chunk)
        end
      end
      file.flush
      file.rewind
      file
    rescue FileTooLarge
      file.close!
      nil
    end

    class FileTooLarge < StandardError; end

    def transcription(audio, model:, language: nil)
      audio.rewind
      parameters = { model: model, file: audio, response_format: "json", language: language }.compact
      client.audio.transcribe(parameters: parameters)["text"].to_s.squish
    end

    def record(message, status:, model: nil, transcript: nil, error: nil)
      message.payload = message.payload.merge("voice_note" => { "status" => status, "model" => model, "error" => error })
      message.voice_transcript = transcript
      message.save!
    end

    def client
      @client ||= Ai::LlmFactory.build.fetch(:llm).client
    end
  end
end
