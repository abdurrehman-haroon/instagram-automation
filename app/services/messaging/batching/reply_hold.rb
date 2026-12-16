module Messaging
  module Batching
    # Whether the reply should wait for a message that is still on its way. Instagram delivers a photo and its
    # caption separately, often the caption first: "how much is this?" answered before the photo arrives asks
    # for a photo the customer already sent. A bare "hi" is nearly always followed by the real message.
    # The AI is already working while the reply is held, so the hold costs little time.
    class ReplyHold
      GREETING = /\A\W*(?:hi+|hello+|hey+|salam|aoa|assalam ?[ou]? ?alaikum|السلام علیکم|سلام)\W*\z/i
      POINTER = /\b(?:this|these|yeh|ye|yah|iski|iska|iske|isko|is (?:ki|ka|ke|ko))\b|یہ|اس (?:کی|کا|کے|کو)/i
      ITEM_MESSAGE_TYPES = %w[image video shared_post story_reply story_mention ad_reply].freeze
      CHECK_EVERY = 0.5

      def initialize(batch:, settings: DmSetting.current)
        @batch = batch
        @settings = settings
      end

      # Holds the reply until the block says a newer message arrived, or the hold ends.
      def wait
        hold_until = self.hold_until
        return if hold_until.nil?

        sleep CHECK_EVERY until Time.current >= hold_until || yield
      end

      # The time to hold the reply until, or nil to send it straight away. 0 seconds turns the hold off.
      def hold_until
        return if settings.photo_wait_seconds.zero?
        return unless greeting_only? || points_at_missing_item?

        batch.latest_message.created_at + settings.photo_wait_seconds.seconds
      end

      private

      attr_reader :batch, :settings

      def text
        batch.latest_message.customer_text.to_s.strip
      end

      def greeting_only?
        batch.messages.all? { |message| message.customer_text.to_s.match?(GREETING) }
      end

      def points_at_missing_item?
        text.match?(POINTER) && !item_sent?
      end

      def item_sent?
        batch.image_urls.present? || batch.shared_content.present? || batch.external_product_links.present? ||
          batch.messages.any? { |message| ITEM_MESSAGE_TYPES.include?(message.message_type) }
      end
    end
  end
end
