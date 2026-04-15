module Instagram
  module Recorders
    class ConversationBatchState
      def initialize(conversation:, messaging_policy:)
        @conversation = conversation
        @messaging_policy = messaging_policy
      end

      def update_after_incoming!(timestamp:, new_message:)
        attributes = { last_message_at: timestamp || Time.current }

        if new_message
          coalesce_until = Time.current + messaging_policy.data.fetch("coalesce_seconds").seconds
          attributes[:ai_batch_until] = [conversation.ai_batch_until, coalesce_until].compact.max
        end

        conversation.update!(attributes)
      end

      private

      attr_reader :conversation, :messaging_policy
    end
  end
end
