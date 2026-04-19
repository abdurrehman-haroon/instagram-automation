module Workflow
  class TurnProcessor
    Result = Struct.new(:status, :reenqueue_at, keyword_init: true) do
      def reenqueue?
        status == :reenqueue
      end
    end

    def initialize(inbound_message:, account: InstagramAccount.singleton)
      @inbound_message = inbound_message
      @conversation = inbound_message.instagram_conversation
      @account = account
      @policy_resolver = Policy::Resolve.new
    end

    def call
      conversation.with_lock do
        conversation.reload
        preflight = Workflow::Turns::Preflight.new(
          conversation: conversation,
          business_content: business_content
        ).call
        return Result.new(status: preflight.status, reenqueue_at: preflight.reenqueue_at) if preflight.terminal?

        messaging_policy = policy_resolver.messaging_policy
        classification = Workflow::IntentClassifier.new(batch: preflight.batch).call
        resolver = Workflow::StateResolver.new(
          current_state: conversation.conversation_state,
          classification: classification,
          latest_message: preflight.batch.latest_message,
          batch: preflight.batch
        )
        plan = resolver.plan
        retrieved_chunks = plan["needs_business_context"] ? retrieve_context(query: preflight.batch.assistant_input) : []
        composer_result = Ai::ReplyComposer.new(
          account: account,
          conversation: conversation,
          batch: preflight.batch,
          state_summary: conversation.conversation_state,
          reply_objective: plan["reply_objective"],
          business_context: retrieved_chunks,
          classification: classification
        ).call
        deterministic_details = Workflow::Contacts::DetailExtractor.new(inbound_batch: preflight.batch).call

        extracted_facts = (composer_result["extracted_facts"] || {}).deep_stringify_keys
        extracted_facts["phone"] ||= deterministic_details["phone_number"]
        extracted_facts["city"] ||= deterministic_details["city_value"]
        new_state = resolver.apply(extracted_facts: extracted_facts)
        conversation.update!(conversation_state: new_state)
        route_to_human_if_ready!(batch: preflight.batch, state: new_state)

        reply_text = Workflow::ReplyGuardrails.new(reply_text: composer_result["reply_text"]).call
        llm_result = {
          "llm_metadata" => (composer_result["llm_metadata"] || {}).merge(
            "classification" => classification,
            "resolver_plan" => plan,
            "conversation_state" => new_state,
            "retrieved_chunks" => retrieved_chunks.map do |chunk|
              {
                "id" => chunk.id,
                "source_kind" => chunk.source_kind,
                "source_key" => chunk.source_key,
                "title" => chunk.title,
                "score" => chunk.score
              }.compact
            end
          )
        }

        Messaging::DispatchReply.new(
          account: account,
          conversation: conversation,
          messaging_policy: messaging_policy
        ).call(
          reply_text: reply_text,
          llm_result: llm_result,
          quick_replies: nil,
          reply_to_platform_message_id: preflight.batch.latest_message.platform_message_id
        )

        conversation.update!(
          last_ai_processed_message_id: preflight.batch.last_message_id,
          ai_batch_until: nil
        )

        Result.new(status: :processed)
      end
    end

    private

    attr_reader :account, :conversation, :inbound_message, :policy_resolver

    def business_content
      @business_content ||= account.business_content || InstagramAccountBusinessContent.new(instagram_account: account)
    end

    def retrieve_context(query:)
      Knowledge::Retriever.new(account: account).call(query: query.to_s)
    end

    def route_to_human_if_ready!(batch:, state:)
      return unless state["ready_for_human_followup"] == true
      return if conversation.handoff_active?

      summary = Workflow::LeadSummaryBuilder.new(
        conversation: conversation,
        batch: batch,
        conversation_state: state
      ).call

      closed_status = InstagramConversation.status_by_slug!("closed")
      resolved_disposition = closed_status.dispositions.active.find_by!(slug: "resolved")
      conversation.update!(
        handoff_active: true,
        handoff_at: Time.current,
        status: closed_status,
        disposition: resolved_disposition
      )

      return if account.email.blank?

      HandoffMailer.with(
        conversation: conversation,
        summary: summary,
        recipient: account.email
      ).buyer_handoff.deliver_now
    rescue StandardError => e
      Rails.logger.error("turn_processor.route_to_human_failed conversation_id=#{conversation.id} error=#{e.message}")
    end
  end
end
