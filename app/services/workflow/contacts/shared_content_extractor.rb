module Workflow
  module Contacts
    class SharedContentExtractor
      SUPPORTED_ATTACHMENT_TYPES = %w[share ig_post template].freeze

      def call(message_payload:)
        grouped = {}

        Array(message_payload["attachments"]).each_with_index do |attachment, index|
          next unless SUPPORTED_ATTACHMENT_TYPES.include?(attachment["type"].to_s)

          payload = attachment["payload"] || {}
          media_id = payload["ig_post_media_id"].presence || payload["media_id"].presence
          group_key = media_id.presence || "attachment_#{index}"
          item = grouped[group_key] ||= {
            "content_type" => "post",
            "media_id" => media_id,
            "title" => nil,
            "asset_url" => nil,
            "source_attachment_types" => []
          }

          item["title"] ||= payload["title"].presence
          item["asset_url"] ||= payload["url"].presence
          item["source_attachment_types"] << attachment["type"].to_s
        end

        if message_payload["story"].is_a?(Hash)
          story = message_payload["story"]
          story_id = story["id"].presence || story["url"].presence
          grouped["story_#{story_id || grouped.length + 1}"] = {
            "content_type" => "story",
            "media_id" => story["id"].presence,
            "title" => story["title"].presence || "Instagram story",
            "asset_url" => story["url"].presence,
            "source_attachment_types" => [ "story" ]
          }.compact
        end

        if message_payload["reply_to"].is_a?(Hash)
          reply_to = message_payload["reply_to"]
          reply_id = reply_to["mid"].presence || reply_to["id"].presence
          grouped["reply_to_#{reply_id || grouped.length + 1}"] = {
            "content_type" => "reply",
            "media_id" => reply_id,
            "title" => "Instagram reply context",
            "source_attachment_types" => [ "reply_to" ]
          }.compact
        end

        grouped.values.map do |item|
          item["source_attachment_types"] = item["source_attachment_types"].compact.uniq
          item.compact
        end.reject { |item| item.except("source_attachment_types").blank? }
      end
    end
  end
end
