module Instagram
  # Keeps our own copy of the photos, voice note and shared post, story or video in a message, because Instagram's links to them expire.
  class SaveMediaJob < ApplicationJob
    MAX_BYTES = 30.megabytes
    PHOTO_TYPES = %w[image/jpeg image/png image/gif image/webp].freeze
    VIDEO_TYPES = %w[video/mp4 video/quicktime].freeze
    FILE_TYPES = %w[application/pdf].freeze
    AUDIO_TYPES = %w[audio/mp4 audio/x-m4a audio/mpeg audio/aac audio/ogg audio/vnd.wave audio/x-wav].freeze

    class NotUsable < StandardError; end

    queue_as :default
    sidekiq_options retry: 0
    # The chat still shows Instagram's link when this fails, so the team isn't emailed.
    retry_on(StandardError, wait: :polynomially_longer, attempts: 5) do |job, error|
      Rails.logger.warn("save_media.gave_up message_id=#{job.arguments.first} error=#{error.class}")
    end
    discard_on(NotUsable) { |job, error| Rails.logger.warn("save_media.skipped message_id=#{job.arguments.first} reason=#{error.message}") }

    def perform(message_id)
      message = InstagramMessage.find_by(id: message_id)
      return if message.nil?

      save_photos(message) if message.image_urls.any? && !message.photos.attached?
      save_recording(message) if message.audio_url.present? && !message.recording.attached?
      save_shared_files(message) if message.shared_media.file_urls.any? && !message.shared_files.attached?
    end

    private

    def save_photos(message)
      message.photos.attach(files_from(message.image_urls, allowed: PHOTO_TYPES, name: "photo"))
    end

    def save_shared_files(message)
      message.shared_files.attach(files_from(message.shared_media.file_urls, allowed: PHOTO_TYPES + VIDEO_TYPES + FILE_TYPES, name: "shared"))
    end

    # All are downloaded before any is saved, so a retry never saves one twice.
    def files_from(urls, allowed:, name:)
      urls.map do |url|
        body, content_type = download(url)
        raise NotUsable, content_type unless allowed.include?(content_type)

        file(body, content_type, name: name)
      end
    end

    def save_recording(message)
      body, content_type = download(message.audio_url)
      # Instagram sends voice notes in a video file that has only sound.
      content_type = "audio/mp4" if content_type == "video/mp4"
      raise NotUsable, content_type unless AUDIO_TYPES.include?(content_type)

      message.recording.attach(file(body, content_type, name: "voice_note"))
    end

    # The type is read from the file itself, not from what the other server says it is.
    def download(url)
      body = +"".b
      response = Faraday.get(url) do |request|
        request.options.timeout = 20
        request.options.on_data = proc do |chunk, received|
          raise NotUsable, "too big" if received > MAX_BYTES

          body << chunk
        end
      end
      raise Faraday::ServerError, "status #{response.status}" unless response.success?

      [ body, Marcel::MimeType.for(StringIO.new(body)) ]
    end

    def file(body, content_type, name:)
      { io: StringIO.new(body), filename: name, content_type: content_type, identify: false }
    end
  end
end
