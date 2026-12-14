module Messaging
  module Batching
    class InboundBatchBuilder
      ACKNOWLEDGEMENT = /\A[\s\p{Extended_Pictographic}\u{FE0F}\u{200D}\p{Emoji_Modifier}.!]*(?:(?:thanks|thank you|thankyou|thx|shukriya|shukria|jazakallah|شکریہ)[\s\p{Extended_Pictographic}\u{FE0F}.!]*)?\z/i
      Batch = Struct.new(
        :messages,
        :shared_content,
        :external_product_links,
        :image_urls,
        :assistant_input,
        :last_message_id,
        :latest_message,
        :batch_cutoff,
        keyword_init: true
      ) do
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

      def initialize(conversation:, batch_cutoff: nil)
        @conversation = conversation
        @batch_cutoff = batch_cutoff || conversation.ai_batch_until || Time.current
      end

      def call
        messages = eligible_messages.to_a
        return empty_batch if messages.empty?

        Batch.new(
          messages: messages,
          shared_content: merged_shared_content(messages),
          external_product_links: merged_external_product_links(messages),
          image_urls: messages.flat_map(&:image_urls).uniq,
          assistant_input: assistant_input_for(messages),
          last_message_id: messages.last.id,
          latest_message: messages.last,
          batch_cutoff: batch_cutoff
        )
      end

      private

      attr_reader :conversation, :batch_cutoff

      def eligible_messages
        conversation.instagram_messages
          .where(direction: :inbound, role: :customer)
          .where("instagram_messages.id > ?", conversation.last_ai_processed_message_id || 0)
          .where("COALESCE(instagram_messages.received_at, instagram_messages.created_at) <= ?", batch_cutoff)
          .order(:id)
      end

      def merged_shared_content(messages)
        Array(messages).flat_map { |message| Array(message.payload["shared_content"]) }
          .each_with_object({}) do |item, grouped|
            next unless item.is_a?(Hash)

            key = item["media_id"].presence || item["asset_url"].presence || item["title"].presence || "shared_content_#{grouped.length + 1}"
            grouped[key] ||= item.stringify_keys.merge("source_attachment_types" => [])
            grouped[key]["source_attachment_types"] |= Array(item["source_attachment_types"]).map(&:to_s)
            grouped[key]["title"] ||= item["title"]
            grouped[key]["asset_url"] ||= item["asset_url"]
          end.values
      end

      def merged_external_product_links(messages)
        Array(messages).flat_map { |message| Array(message.payload["external_product_links"]) }
          .map(&:to_s)
          .reject(&:blank?)
          .uniq
      end

      def assistant_input_for(messages)
        messages.map.with_index(1) do |message, index|
          lines = [ "Inbound item #{index}:" ]
          lines << "Customer text: #{message.content}" if message.content.present?
          lines << "Photos sent: #{message.image_urls.size}" if message.image_urls.any?
          Array(message.payload["shared_content"]).each do |item|
            next unless item.is_a?(Hash)

            lines << "Shared content type: #{item['content_type'] || 'post'}"
            lines << "Shared content title: #{item['title']}" if item["title"].present?
            lines << "Shared content media id: #{item['media_id']}" if item["media_id"].present?
            lines << "Shared content asset url: #{item['asset_url']}" if item["asset_url"].present?
          end
          Array(message.payload["external_product_links"]).each do |url|
            lines << "External product link: #{url}"
          end
          lines << "Timestamp: #{message.timestamp}" if message.timestamp.present?
          lines.join("\n")
        end.join("\n\n")
      end

      def empty_batch
        Batch.new(
          messages: [],
          shared_content: [],
          external_product_links: [],
          image_urls: [],
          assistant_input: "",
          last_message_id: nil,
          latest_message: nil,
          batch_cutoff: batch_cutoff
        )
      end
    end
  end
end
