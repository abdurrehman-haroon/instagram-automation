module Workflow
  module Contacts
    class SharedContentExtractor
      SUPPORTED_ATTACHMENT_TYPES = %w[share ig_post].freeze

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

        grouped.values.map do |item|
          item["source_attachment_types"] = item["source_attachment_types"].compact.uniq
          item.compact
        end.reject { |item| item.except("source_attachment_types").blank? }
      end
    end
  end
end
