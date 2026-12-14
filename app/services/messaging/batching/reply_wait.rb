module Messaging
  module Batching
    # How long to wait for more messages before answering, so split messages become one AI call.
    class ReplyWait
      QUESTION = /[?؟]/
      GREETING = /\A\W*(?:hi+|hello+|hey+|salam|aoa|assalam ?[ou]? ?alaikum|السلام علیکم|سلام)\W*\z/i
      LINK = %r{https?://\S+}

      def initialize(settings: DmSetting.current)
        @settings = settings
      end

      # The time to answer at, never later than the maximum after the first unanswered message.
      def answer_at(text:, first_unanswered_at:, now: Time.current)
        [ now + seconds_for(text.to_s), first_unanswered_at + settings.reply_wait_max_seconds ].min
      end

      private

      attr_reader :settings

      def seconds_for(text)
        words = text.gsub(LINK, "").strip
        # A greeting, or a photo, post or link on its own, is usually followed by the real message.
        return settings.reply_wait_long_seconds if words.blank? || words.match?(GREETING)

        complete = words.match?(QUESTION) || text.match?(LINK) || text.match?(Workflow::Contacts::DetailExtractor::PHONE_REGEX)
        complete ? settings.reply_wait_short_seconds : settings.reply_wait_seconds
      end
    end
  end
end
