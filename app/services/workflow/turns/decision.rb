module Workflow
  module Turns
    class Decision
      def initialize(conversation:, account:, business_content:, batch:, policy_resolver:)
        @conversation = conversation
        @account = account
        @business_content = business_content
        @batch = batch
        @policy_resolver = policy_resolver
      end

      def call
        flow_definition = Workflow::Checkpoints::FlowResolver.new(account: account).call
        conversation_policy = policy_resolver.conversation_policy(flow_slug: flow_definition["slug"])
        messaging_policy = policy_resolver.messaging_policy

        llm_result = Ai::GenerateReply.new(
          conversation: conversation,
          inbound_message: batch.latest_message,
          inbound_batch: batch,
          account: account,
          flow_definition: flow_definition
        ).call

        extracted_details = Workflow::Contacts::DetailExtractor.new(inbound_batch: batch).call
        buyer_details = Workflow::Contacts::DetailPersister.new(
          conversation: conversation,
          extracted_details: extracted_details,
          current_state: conversation.sales_checkpoint_state
        ).call
        checkpoint_state = Workflow::Checkpoints::Tracker.new(
          conversation: conversation,
          inbound_batch: batch,
          llm_result: llm_result,
          buyer_details: buyer_details,
          flow_definition: flow_definition
        ).call

        llm_result["llm_metadata"] ||= {}
        llm_result["llm_metadata"]["resolved_checkpoint_state"] = checkpoint_state
        llm_result["llm_metadata"]["extracted_details"] = extracted_details
        llm_result["llm_metadata"]["flow_definition"] = flow_definition
        llm_result["llm_metadata"]["conversation_policy_key"] = conversation_policy.key
        llm_result["llm_metadata"]["conversation_policy_version"] = conversation_policy.version
        llm_result["llm_metadata"]["conversation_policy_mode"] = conversation_policy.mode
        llm_result["llm_metadata"]["messaging_policy_key"] = messaging_policy.key
        llm_result["llm_metadata"]["messaging_policy_version"] = messaging_policy.version

        eligibility = Workflow::Handoff::Eligibility.new(
          conversation: conversation,
          account: account,
          business_content: business_content,
          inbound_batch: batch,
          llm_result: llm_result,
          checkpoint_state: checkpoint_state,
          flow_definition: flow_definition
        ).call
        llm_result["llm_metadata"]["handoff_eligibility_checks"] = eligibility["checks"]

        enforcer = Policy::ReplyRules.new(
          llm_result: llm_result,
          checkpoint_state: checkpoint_state,
          eligibility: eligibility,
          flow_definition: flow_definition,
          conversation_policy: conversation_policy
        )
        llm_result = enforcer.call

        Workflow::Turns::TurnResult.new(
          batch: batch,
          flow_definition: flow_definition,
          conversation_policy: conversation_policy,
          messaging_policy: messaging_policy,
          llm_result: llm_result,
          checkpoint_state: checkpoint_state,
          eligibility: eligibility,
          enforcer: enforcer
        )
      end

      private

      attr_reader :account, :batch, :business_content, :conversation, :policy_resolver
    end
  end
end
