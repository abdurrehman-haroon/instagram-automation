module Workflow
  module Turns
    class Preflight
      Result = Struct.new(:status, :batch, keyword_init: true) do
        def terminal?
          %i[suppressed noop].include?(status)
        end
      end

      def initialize(conversation:, business_content:)
        @conversation = conversation
        @business_content = business_content
      end

      def call
        conversation.clear_handoff_if_expired!(business_content: business_content)
        return Result.new(status: :suppressed) if conversation.handoff_cooldown_active?(business_content: business_content)

        batch = Messaging::Batching::InboundBatchBuilder.new(conversation: conversation).call
        return Result.new(status: :noop) if batch.empty?

        Result.new(status: :continue, batch: batch)
      end

      private

      attr_reader :business_content, :conversation
    end
  end
end
