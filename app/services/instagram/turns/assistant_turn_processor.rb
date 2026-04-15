module Instagram
  module Turns
    class AssistantTurnProcessor
      Result = Struct.new(:status, :reenqueue_at, keyword_init: true) do
        def reenqueue?
          status == :reenqueue
        end
      end

      def initialize(inbound_message:, account: InstagramAccount.singleton)
        @inbound_message = inbound_message
        @conversation = inbound_message.instagram_conversation
        @account = account
        @business_content = account.business_content || InstagramAccountBusinessContent.new(instagram_account: account)
        @policy_resolver = Instagram::Policies::PolicyResolver.new
      end

      def call
        conversation.with_lock do
          conversation.reload
          preflight = Instagram::Turns::TurnPreflight.new(
            conversation: conversation,
            business_content: business_content
          ).call
          return Result.new(status: preflight.status, reenqueue_at: preflight.reenqueue_at) if preflight.terminal?

          decision = Instagram::Turns::TurnDecision.new(
            conversation: conversation,
            account: account,
            business_content: business_content,
            batch: preflight.batch,
            policy_resolver: policy_resolver
          ).call

          Instagram::Turns::TurnExecution.new(
            conversation: conversation,
            account: account,
            decision: decision
          ).call

          Result.new(status: :processed)
        end
      end

      private

      attr_reader :account, :business_content, :conversation, :inbound_message, :policy_resolver
    end
  end
end
