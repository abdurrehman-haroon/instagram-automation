module Messaging
  module Batching
    # Whether to wait for a message that is still on its way before calling the AI. Instagram delivers a photo
    # and its caption separately, often the caption 4 to 7 seconds first: an AI call started on "how much is
    # this?" alone is nearly always thrown away when the photo lands. A bare "hi" is nearly always followed by
    # the real message. When the customer sent an item in the last few minutes, "this" can mean that one, so
    # there is no wait; a new photo that still arrives is caught by the check before sending.
    class ReplyHold
      GREETING = /\A\W*(?:hi+|hello+|hey+|salam|aoa|assalam ?[ou]? ?alaikum|السلام علیکم|سلام)\W*\z/i
      POINTER = /\b(?:this|these|yeh|ye|yah|iski|iska|iske|isko|is (?:ki|ka|ke|ko))\b|یہ|اس (?:کی|کا|کے|کو)/i
      ITEM_MESSAGE_TYPES = %w[image video shared_post story_reply story_mention ad_reply].freeze
      CHECK_EVERY = 0.5
      RECENT_ITEM = 10.minutes

      def initialize(batch:, conversation:, settings: DmSetting.current)
        @batch = batch
        @conversation = conversation
        @settings = settings
      end

      # Waits until the block says a newer message arrived, or the hold ends.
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

      attr_reader :batch, :conversation, :settings

      def text
        batch.latest_message.customer_text.to_s.strip
      end

      def greeting_only?
        batch.messages.all? { |message| message.customer_text.to_s.match?(GREETING) }
      end

      def points_at_missing_item?
        text.match?(POINTER) && !item_sent? && !recent_item_before_batch?
      end

      def recent_item_before_batch?
        earlier = conversation.instagram_messages.inbound_scope.customer_scope
          .where(instagram_messages: { id: ...batch.messages.first.id })
          .where(instagram_messages: { created_at: RECENT_ITEM.ago.. })
        earlier.where(message_type: ITEM_MESSAGE_TYPES).or(earlier.where("instagram_messages.content ~* 'https?://'")).exists?
      end

      def item_sent?
        batch.image_urls.present? || batch.shared_content.present? || batch.external_product_links.present? ||
          batch.messages.any? { |message| ITEM_MESSAGE_TYPES.include?(message.message_type) }
      end
    end
  end
end
