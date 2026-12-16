module Messaging
  module Batching
    class InboundBatchBuilder
      ACKNOWLEDGEMENT = /\A[\s\p{Extended_Pictographic}\u{FE0F}\u{200D}\p{Emoji_Modifier}.!]*(?:(?:thanks|thank you|thankyou|thx|shukriya|shukria|jazakallah|شکریہ)[\s\p{Extended_Pictographic}\u{FE0F}.!]*)?\z/i
      Batch = Struct.new(:messages, :shared_content, :external_product_links, :image_urls, :last_message_id, :latest_message, keyword_init: true) do
        def empty?
          messages.blank?
        end

        # Only an emoji or a thank you, which needs no answer. "ok" is left out: it can mean yes.
        def only_acknowledgement?
          shared_content.blank? && external_product_links.blank? && image_urls.blank? &&
            messages.all? { |message| message.audio_url.blank? && message.customer_text.to_s.match?(ACKNOWLEDGEMENT) }
        end

        def message_ids
          Array(messages).map(&:id)
        end
      end

      def initialize(conversation:)
        @conversation = conversation
      end

      # The customer's messages since the last one the bot answered.
      def call
        messages = conversation.instagram_messages
          .where(direction: :inbound, role: :customer)
          .where("instagram_messages.id > ?", conversation.last_ai_processed_message_id || 0)
          .where("COALESCE(instagram_messages.received_at, instagram_messages.created_at) <= ?", Time.current)
          .order(:id)
          .to_a

        links = messages.flat_map { |message| Array(message.payload["external_product_links"]) }
        Batch.new(
          messages: messages,
          shared_content: merged_shared_content(messages),
          external_product_links: links.map(&:to_s).compact_blank.uniq,
          image_urls: messages.flat_map(&:image_urls).uniq,
          last_message_id: messages.last&.id,
          latest_message: messages.last
        )
      end

      private

      attr_reader :conversation

      # The same post shared twice (or as a post and its link preview) is one item.
      def merged_shared_content(messages)
        merged = {}
        messages.each do |message|
          Array(message.payload["shared_content"]).each do |item|
            next unless item.is_a?(Hash)

            key = item["media_id"].presence || item["asset_url"].presence || item["title"].presence || "shared_content_#{merged.size + 1}"
            merged[key] ||= item.stringify_keys.merge("source_attachment_types" => [])
            merged[key]["source_attachment_types"] |= Array(item["source_attachment_types"]).map(&:to_s)
            merged[key]["title"] ||= item["title"]
            merged[key]["asset_url"] ||= item["asset_url"]
          end
        end
        merged.values
      end
    end
  end
end
