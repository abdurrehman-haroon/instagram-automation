module Messaging
  module Batching
    # How long to wait for more messages before answering, so split messages become one AI call.
    class ReplyWait
      QUESTION = /[?؟]/
      GREETING = /\A\W*(?:hi+|hello+|hey+|salam|aoa|assalam ?[ou]? ?alaikum|السلام علیکم|سلام)\W*\z/i
      LINK = %r{https?://\S+}
      # "How much is this?" sent with a photo: Instagram often delivers the text first and the photo seconds later.
      POINTER = /\b(?:this|these|yeh|ye|yah|iski|iska|iske|isko|is (?:ki|ka|ke|ko))\b|یہ|اس (?:کی|کا|کے|کو)/i

      def initialize(settings: DmSetting.current)
        @settings = settings
      end

      # The time to answer at, never later than the maximum after the first unanswered message.
      # item_sent says whether a photo, video, post or link already came with the unanswered messages.
      def answer_at(text:, first_unanswered_at:, item_sent: false, now: Time.current)
        [ now + seconds_for(text.to_s, item_sent), first_unanswered_at + settings.reply_wait_max_seconds ].min
      end

      private

      attr_reader :settings

      def seconds_for(text, item_sent)
        words = text.gsub(LINK, "").strip
        # A greeting, or a photo, post or link on its own, is usually followed by the real message.
        return settings.reply_wait_long_seconds if words.blank? || words.match?(GREETING)
        # It points at an item that hasn't arrived yet, so wait for it as long as allowed.
        return settings.reply_wait_max_seconds if words.match?(POINTER) && !item_sent && !text.match?(LINK)

        complete = words.match?(QUESTION) || text.match?(LINK) || text.match?(Workflow::Contacts::DetailExtractor::PHONE_REGEX)
        complete ? settings.reply_wait_short_seconds : settings.reply_wait_seconds
      end
    end
  end
end
