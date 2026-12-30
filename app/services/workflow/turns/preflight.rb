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
        return Result.new(status: :suppressed) if conversation.instagram_contact.personal?

        conversation.clear_handoff_if_expired!(business_content: business_content)
        if conversation.handoff_cooldown_active?(business_content: business_content)
          record_items_for_the_team
          return Result.new(status: :suppressed)
        end

        batch = Messaging::Batching::InboundBatchBuilder.new(conversation: conversation).call
        return Result.new(status: :noop) if batch.empty?

        Result.new(status: :continue, batch: batch)
      end

      private

      attr_reader :business_content, :conversation

      # The team has the chat, so the bot stays quiet, but links and posts they send still go on the lead for the team.
      # Photos stay in the chat for the team to see; reading them would need the AI.
      def record_items_for_the_team
        lead = conversation.open_lead
        return if lead.nil?

        batch = Messaging::Batching::InboundBatchBuilder.new(conversation: conversation).call
        return if batch.empty?

        facts = Ai::OutputValidator.neutral_facts(conversation.chat_state["language"])
        Leads::TurnItems.new(conversation: conversation, batch: batch).record!(facts: facts, phone_given: false)
      end
    end
  end
end
