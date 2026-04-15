module Instagram
  module Turns
    class TurnPreflight
      Result = Struct.new(:status, :batch, :reenqueue_at, keyword_init: true) do
        def terminal?
          %i[suppressed reenqueue noop].include?(status)
        end
      end

      def initialize(conversation:, business_content:)
        @conversation = conversation
        @business_content = business_content
      end

      def call
        conversation.clear_handoff_if_expired!(business_content: business_content)
        return Result.new(status: :suppressed) if conversation.handoff_cooldown_active?(business_content: business_content)
        return Result.new(status: :reenqueue, reenqueue_at: conversation.ai_batch_until) if ai_batch_open?

        batch = Instagram::Batching::InboundBatchBuilder.new(
          conversation: conversation,
          batch_cutoff: conversation.ai_batch_until || Time.current
        ).call
        if batch.empty?
          conversation.update!(ai_batch_until: nil) if conversation.ai_batch_until.present?
          return Result.new(status: :noop)
        end

        Result.new(status: :continue, batch: batch)
      end

      private

      attr_reader :business_content, :conversation

      def ai_batch_open?
        conversation.ai_batch_until.present? && Time.current < conversation.ai_batch_until
      end
    end
  end
end
