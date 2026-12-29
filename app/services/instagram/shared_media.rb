module Instagram
  # The post, reel, story, video, GIF, file or ad in a message, read from Instagram's message object, for showing it in
  # the chat. Photos and voice notes the sender attached are not here: see InstagramMessage#image_urls and #audio_url.
  class SharedMedia
    POST_TYPES = %w[ig_post ig_reel reel share media].freeze
    ATTACHED_LABELS = { "video" => "Video", "animated_image" => "GIF", "file" => "File" }.freeze
    STORY_TYPES = %w[story_mention story ig_story].freeze
    # A reel, and sometimes a post, comes as a link to its page, not as a file.
    PAGE = %r{\Ahttps://(?:www\.)?instagram\.com/(p|reel|tv)/([\w-]+)}

    def initialize(message)
      @message = message.to_h
    end

    def any?
      label.present?
    end

    def label
      return "Replied to a story" if replied_story_url
      return story["type"] == "story_mention" ? "Mentioned you in their story" : "Story" if story
      return "Reel" if page_url&.include?("/reel/") || post&.dig("type").to_s.include?("reel")
      return "Post" if post
      return ATTACHED_LABELS[attached.first["type"]] if attached.any?
      return "Disappearing photo or video. Instagram only shows it in its own app." if attachment(%w[ephemeral])

      "Came from an ad" if ad_photo_url
    end

    def caption
      post&.dig("payload", "title").presence
    end

    # Files we keep a copy of. Meta doesn't allow keeping a customer's own story, which is meant to disappear after a day.
    # A story they reply to is ours, and one the team replies to (an echo) is theirs.
    def file_urls
      post_file = post_url unless page_url
      our_story = replied_story_url unless message["is_echo"]
      [ post_file, *attached.map { |item| https(item.dig("payload", "url")) }, our_story, ad_photo_url ].compact
    end

    # Shown as links while there is no copy.
    def temporary_urls
      [ *file_urls, replied_story_url, https(story&.dig("payload", "url")) ].compact.uniq
    end

    def page_url
      post_url if post_url&.match?(PAGE)
    end

    # Instagram's own player for a public post or reel.
    def embed_url
      kind, code = page_url.to_s.match(PAGE)&.captures
      "https://www.instagram.com/#{kind}/#{code}/embed/" if code
    end

    private

    attr_reader :message

    def post
      attachment(POST_TYPES)
    end

    def post_url
      https(post&.dig("payload", "url"))
    end

    def attached
      attachments.select { |item| ATTACHED_LABELS.key?(item["type"]) }
    end

    def story
      attachment(STORY_TYPES)
    end

    def replied_story_url
      replied_to = message["story"].presence || (message["reply_to"]["story"] if message["reply_to"].is_a?(Hash))
      https(replied_to["url"]) if replied_to.is_a?(Hash)
    end

    def ad_photo_url
      https(message.dig("referral", "ads_context_data", "photo_url"))
    end

    def attachment(types)
      attachments.find { |item| types.include?(item["type"]) }
    end

    def attachments
      Array(message["attachments"]).select { |item| item.is_a?(Hash) }
    end

    def https(url)
      url if url.to_s.start_with?("https://")
    end
  end
end
