module Dms
  class ProcessAiTurn
    FIRST_AI_MESSAGE_DISCLAIMER = "Faradini AI note: I’m an automated assistant and can make mistakes. Our team confirms final price, availability, and order details.".freeze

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
      delivery_error = nil
      result = conversation.with_lock do
        conversation.reload
        preflight = Workflow::Turns::Preflight.new(
          conversation: conversation,
          business_content: business_content
        ).call
        return Result.new(status: preflight.status, reenqueue_at: preflight.reenqueue_at) if preflight.terminal?

        messaging_policy = policy_resolver.messaging_policy
        classification = Workflow::IntentClassifier.new(batch: preflight.batch).call
        current_state = state_with_contact_details(conversation.conversation_state)
        resolver = Workflow::StateResolver.new(
          current_state: current_state,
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
          state_summary: current_state,
          reply_objective: plan["reply_objective"],
          business_context: retrieved_chunks,
          classification: classification,
          reply_plan: plan
        ).call
        deterministic_details = Workflow::Contacts::DetailExtractor.new(inbound_batch: preflight.batch).call

        extracted_facts = (composer_result["extracted_facts"] || {}).deep_stringify_keys
        extracted_facts["phone"] = deterministic_details["phone_number"] if deterministic_details["phone_number"].present?
        extracted_facts["city"] = city_fact_for(
          extracted_city: extracted_facts["city"],
          deterministic_city: deterministic_details["city_value"],
          plan: plan
        )
        new_state = resolver.apply(extracted_facts: extracted_facts)
        before_turn = conversation.slice(:conversation_state, :status, :disposition)
        conversation.update!(conversation_state: new_state)
        sync_contact_details!(state: new_state, extracted_facts: extracted_facts)
        conversation.apply_workflow_status!(state: new_state)
        route_to_human_if_ready!(batch: preflight.batch, state: new_state)

        reply_text = Workflow::ReplyGuardrails.new(reply_text: composer_result["reply_text"]).call
        reply_text = append_first_ai_message_disclaimer(reply_text)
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

        begin
          Dms::Sender.new(
            account: account,
            conversation: conversation,
            messaging_policy: messaging_policy
          ).call(
            reply_text: reply_text,
            metadata: llm_result["llm_metadata"] || {},
            quick_replies: nil,
            reply_to_platform_message_id: preflight.batch.latest_message.platform_message_id
          )
        rescue MetaGraph::Error => e
          # Raising here would roll back the failed message Sender just recorded, so commit first.
          delivery_error = e
          # The customer never saw this reply, so forget it was asked. Keep a handoff: the team has been emailed.
          conversation.update!(before_turn) unless conversation.handoff_active?
          next
        end

        conversation.update!(
          last_ai_processed_message_id: preflight.batch.last_message_id,
          ai_batch_until: nil
        )

        Result.new(status: :processed)
      end
      raise delivery_error if delivery_error

      result
    end

    private

    attr_reader :account, :conversation, :inbound_message, :policy_resolver

    def business_content
      @business_content ||= account.business_content || InstagramAccountBusinessContent.new(instagram_account: account)
    end

    def retrieve_context(query:)
      Knowledge::Retriever.new(account: account).call(query: query.to_s)
    end

    def append_first_ai_message_disclaimer(reply_text)
      return reply_text unless first_ai_reply?

      [ reply_text, FIRST_AI_MESSAGE_DISCLAIMER ].join("\n\n")
    end

    def first_ai_reply?
      !conversation.instagram_messages.outbound_scope.assistant_scope.not_failed.exists?
    end

    def state_with_contact_details(state)
      hydrated = InstagramConversation.normalize_conversation_state(state).deep_dup
      contact = conversation.instagram_contact
      return hydrated if contact.blank?

      details = hydrated.fetch("customer_details").deep_dup
      details["phone"] ||= contact.phone_number.to_s.strip.presence
      details["city"] ||= contact.city.to_s.strip.presence
      hydrated["customer_details"] = details

      InstagramConversation.normalize_conversation_state(hydrated)
    end

    def sync_contact_details!(state:, extracted_facts:)
      contact = conversation.instagram_contact
      return if contact.blank?

      details = state.fetch("customer_details", {}).deep_stringify_keys
      attrs = {}
      assign_contact_detail!(
        attrs: attrs,
        contact: contact,
        contact_field: :phone_number,
        extracted_value: extracted_facts["phone"],
        state_value: details["phone"]
      )
      assign_contact_detail!(
        attrs: attrs,
        contact: contact,
        contact_field: :city,
        extracted_value: extracted_facts["city"],
        state_value: nil
      )

      contact.update!(attrs) if attrs.any?
    end

    def assign_contact_detail!(attrs:, contact:, contact_field:, extracted_value:, state_value:)
      extracted = extracted_value.to_s.strip.presence
      from_state = state_value.to_s.strip.presence
      value = extracted || from_state
      return if value.blank?
      return if extracted.blank? && contact.public_send(contact_field).present?

      attrs[contact_field] = value if contact.public_send(contact_field) != value
    end

    def city_fact_for(extracted_city:, deterministic_city:, plan:)
      return nil unless plan["next_required_detail"].to_s == "city" || plan["reply_objective"].to_s == "collect_city"

      deterministic_city.to_s.strip.presence || extracted_city.to_s.strip.presence
    end

    def route_to_human_if_ready!(batch:, state:)
      return unless state["ready_for_human_followup"] == true
      Handoffs::Activate.call(
        conversation: conversation,
        account: account,
        reason: "ready_for_human_followup",
        batch: batch,
        conversation_state: state
      )
    rescue StandardError => e
      Rails.logger.error("process_ai_turn.route_to_human_failed conversation_id=#{conversation.id} error=#{e.message}")
    end
  end
end
