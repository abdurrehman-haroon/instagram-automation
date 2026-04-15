module Instagram
  module Turns
    class TurnExecution
      def initialize(conversation:, account:, decision:)
        @conversation = conversation
        @account = account
        @decision = decision
      end

      def call
        if decision.eligibility["eligible"]
          Conversations::ActivateHandoff.new(
            conversation: conversation,
            account: account,
            inbound_batch: decision.batch,
            llm_result: decision.llm_result,
            eligibility: decision.eligibility
          ).call
        else
          Conversations::StateUpdater.new(
            conversation: conversation,
            inbound_message: decision.batch.latest_message,
            llm_result: decision.llm_result
          ).call

          reply_text = Conversations::ReplyGuardrails.new(
            reply_text: decision.llm_result["reply_text"]
          ).call

          Instagram::Delivery::ReplyDispatcher.new(
            account: account,
            conversation: conversation,
            messaging_policy: decision.messaging_policy
          ).call(
            reply_text: reply_text,
            llm_result: decision.llm_result,
            quick_replies: decision.enforcer.quick_replies,
            reply_to_platform_message_id: decision.batch.latest_message.platform_message_id
          )
        end

        mark_batch_processed!
      end

      private

      attr_reader :account, :conversation, :decision

      def mark_batch_processed!
        conversation.update!(
          last_ai_processed_message_id: decision.batch.last_message_id,
          ai_batch_until: nil
        )
      end
    end
  end
end
