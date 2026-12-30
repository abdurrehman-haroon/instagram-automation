module Workflow
  module Contacts
    class SharedContentExtractor
      REEL_TYPES = %w[ig_reel reel].freeze
      SUPPORTED_ATTACHMENT_TYPES = [ *%w[share ig_post template], *REEL_TYPES ].freeze

      def call(message_payload:)
        grouped = {}

        Array(message_payload["attachments"]).each_with_index do |attachment, index|
          next unless SUPPORTED_ATTACHMENT_TYPES.include?(attachment["type"].to_s)

          payload = attachment["payload"] || {}
          media_id = payload["ig_post_media_id"].presence || payload["reel_video_id"].presence || payload["media_id"].presence
          # A typed phone number comes as a contact card: a template with no post in it.
          next if media_id.nil? && payload["url"].blank? && payload["title"].blank?

          group_key = media_id.presence || "attachment_#{index}"
          item = grouped[group_key] ||= {
            # Instagram::SharedReels makes it a "post" when it is ours.
            "content_type" => REEL_TYPES.include?(attachment["type"].to_s) ? "reel" : "post",
            "media_id" => media_id,
            "title" => nil,
            "asset_url" => nil,
            "source_attachment_types" => []
          }

          item["title"] ||= payload["title"].presence
          item["asset_url"] ||= payload["url"].presence
          item["source_attachment_types"] << attachment["type"].to_s
        end

        story = message_payload["story"].presence || message_payload.dig("reply_to", "story")
        if story.is_a?(Hash)
          story_id = story["id"].presence || story["url"].presence
          grouped["story_#{story_id || grouped.length + 1}"] = {
            "content_type" => "story",
            "media_id" => story["id"].presence,
            "title" => story["title"].presence || "Instagram story",
            "asset_url" => story["url"].presence,
            "source_attachment_types" => [ "story" ]
          }.compact
        end

        # A message that starts from an Instagram ad says which ad.
        ad = message_payload["referral"]
        if ad.is_a?(Hash) && ad["source"].to_s.casecmp?("ADS")
          grouped["ad_#{ad["ad_id"] || grouped.length + 1}"] = {
            "content_type" => "ad",
            "media_id" => ad["ad_id"].presence,
            "title" => ad.dig("ads_context_data", "ad_title").presence || "Instagram ad",
            "asset_url" => ad.dig("ads_context_data", "photo_url").presence,
            "source_attachment_types" => [ "ad" ]
          }.compact
        end

        if message_payload["reply_to"].is_a?(Hash)
          reply_to = message_payload["reply_to"]
          reply_id = reply_to["mid"].presence || reply_to["id"].presence
          grouped["reply_to_#{reply_id || grouped.length + 1}"] = {
            "content_type" => "reply",
            "media_id" => reply_id,
            "title" => story.present? ? "Instagram story reply reference" : "Instagram reply reference",
            "source_attachment_types" => [ "reply_to" ]
          }.compact
        end

        items = grouped.values.map do |item|
          item["source_attachment_types"] = item["source_attachment_types"].compact.uniq
          item.compact
        end
        items.reject { |item| item.except("source_attachment_types").blank? }
      end
    end
  end
end
