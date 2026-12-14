require "test_helper"

module Dms
  class ProcessAiTurnTest < ActiveSupport::TestCase
    test "appends disclaimer to the first AI reply only" do
      conversation = create_conversation!
      inbound = create_message!(
        conversation: conversation,
        direction: "inbound",
        role: "customer",
        content: "price?"
      )
      turn = ProcessAiTurn.new(inbound_message: inbound, account: connected_account)

      first_reply = turn.send(:append_first_ai_message_disclaimer, "Please share the exact item reference.")

      assert_includes first_reply, "Please share the exact item reference."
      assert_includes first_reply, ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER

      create_message!(
        conversation: conversation,
        direction: "outbound",
        role: "assistant",
        content: first_reply
      )

      second_reply = turn.send(:append_first_ai_message_disclaimer, "Thanks.")

      assert_equal "Thanks.", second_reply
    end

    test "syncs customer details from conversation state to contact" do
      conversation = create_conversation!
      inbound = create_message!(
        conversation: conversation,
        direction: "inbound",
        role: "customer",
        content: "0300 0000000 Karachi"
      )
      state = InstagramConversation.default_conversation_state.merge(
        "customer_details" => {
          "phone" => "+923000000000",
          "city" => "Karachi",
          "size" => nil,
          "variation" => nil
        }
      )

      ProcessAiTurn.new(inbound_message: inbound, account: connected_account).send(
        :sync_contact_details!,
        state: state,
        extracted_facts: {
          "phone" => "+923000000000",
          "city" => "Karachi"
        }
      )

      contact = conversation.instagram_contact.reload
      assert_equal "+923000000000", contact.phone_number
      assert_equal "Karachi", contact.city
    end

    test "does not overwrite existing contact details from stale state only" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923009999999", city: "Lahore")
      inbound = create_message!(
        conversation: conversation,
        direction: "inbound",
        role: "customer",
        content: "ok"
      )
      state = InstagramConversation.default_conversation_state.merge(
        "customer_details" => {
          "phone" => "+923000000000",
          "city" => "Karachi",
          "size" => nil,
          "variation" => nil
        }
      )
      turn = ProcessAiTurn.new(inbound_message: inbound, account: connected_account)

      turn.send(:sync_contact_details!, state: state, extracted_facts: {})

      contact = conversation.instagram_contact.reload
      assert_equal "+923009999999", contact.phone_number
      assert_equal "Lahore", contact.city
    end

    test "hydrates missing conversation details from saved contact details before planning" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923000000000", city: "Karachi")
      inbound = create_message!(
        conversation: conversation,
        direction: "inbound",
        role: "customer",
        content: "proceed"
      )
      state = InstagramConversation.default_conversation_state.merge(
        "customer_details" => {
          "phone" => nil,
          "city" => nil,
          "size" => nil,
          "variation" => nil
        }
      )

      hydrated = ProcessAiTurn.new(inbound_message: inbound, account: connected_account).send(
        :state_with_contact_details,
        state
      )

      assert_equal "+923000000000", hydrated.dig("customer_details", "phone")
      assert_equal "Karachi", hydrated.dig("customer_details", "city")
    end

    test "keeps existing conversation details when hydrating from contact" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923009999999", city: "Lahore")
      inbound = create_message!(
        conversation: conversation,
        direction: "inbound",
        role: "customer",
        content: "proceed"
      )
      state = InstagramConversation.default_conversation_state.merge(
        "customer_details" => {
          "phone" => "+923000000000",
          "city" => "Karachi",
          "size" => nil,
          "variation" => nil
        }
      )

      hydrated = ProcessAiTurn.new(inbound_message: inbound, account: connected_account).send(
        :state_with_contact_details,
        state
      )

      assert_equal "+923000000000", hydrated.dig("customer_details", "phone")
      assert_equal "Karachi", hydrated.dig("customer_details", "city")
    end

    test "does not accept hallucinated city before city collection step" do
      conversation = create_conversation!
      inbound = create_message!(
        conversation: conversation,
        direction: "inbound",
        role: "customer",
        content: "i want this"
      )
      turn = ProcessAiTurn.new(inbound_message: inbound, account: connected_account)

      city = turn.send(
        :city_fact_for,
        extracted_city: "this",
        deterministic_city: nil,
        plan: { "reply_objective" => "acknowledge_reference_wait_for_intent", "next_required_detail" => nil }
      )

      assert_nil city
    end

    test "hands over to the team when phone and city arrive in one message" do
      conversation = create_conversation!
      conversation.update!(conversation_state: ready_for_handoff_state.deep_merge("customer_details" => { "phone" => nil, "city" => nil }))
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "Lahore, 03000000000")
      turn = ProcessAiTurn.new(inbound_message: inbound, account: connected_account)
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: conversation, batch_cutoff: Time.current).call
      details = Workflow::Contacts::DetailExtractor.new(inbound_batch: batch).call
      resolver = Workflow::StateResolver.new(
        current_state: conversation.conversation_state,
        classification: Workflow::IntentClassifier.new(batch: batch).call,
        latest_message: batch.latest_message,
        batch: batch
      )
      city = turn.send(:city_fact_for, extracted_city: nil, deterministic_city: details["city_value"],
        city_with_phone: details["city_with_phone"], plan: resolver.plan)
      state = resolver.apply(extracted_facts: { "phone" => details["phone_number"], "city" => city })

      assert_equal "confirm_human_followup", resolver.plan["reply_objective"]
      assert_equal "Lahore", state.dig("customer_details", "city")
      assert state["ready_for_human_followup"]
    end

    test "accepts any city text at city collection step" do
      conversation = create_conversation!
      inbound = create_message!(
        conversation: conversation,
        direction: "inbound",
        role: "customer",
        content: "Mardan"
      )
      turn = ProcessAiTurn.new(inbound_message: inbound, account: connected_account)

      city = turn.send(
        :city_fact_for,
        extracted_city: "Mardan",
        deterministic_city: nil,
        plan: { "reply_objective" => "collect_city", "next_required_detail" => "city" }
      )

      assert_equal "Mardan", city
    end

    test "failed send keeps the failure on record and leaves the message for the next turn" do
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "price?")
      state_before = conversation.conversation_state
      status_before = conversation.status

      error = assert_raises(MetaGraph::Error) { run_turn_with_failing_send(inbound) }

      assert_equal "token expired", error.message
      failed = conversation.instagram_messages.find_by!(direction: "outbound")
      assert_equal "message_failed", failed.status.slug
      assert_equal "token_error", failed.disposition.slug
      assert_includes failed.content, "Which item do you mean?"
      assert_equal inbound.platform_message_id, failed.in_reply_to_platform_message_id

      conversation.reload
      assert_equal state_before, conversation.conversation_state
      assert_equal status_before, conversation.status
      assert_nil conversation.last_ai_processed_message_id
    end

    test "failed send keeps a handoff that the team was already emailed about" do
      conversation = create_conversation!
      conversation.update!(conversation_state: ready_for_handoff_state)
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "yes i want to order")

      assert_raises(MetaGraph::Error) { run_turn_with_failing_send(inbound) }

      conversation.reload
      assert_equal 1, ActionMailer::Base.deliveries.length
      assert conversation.handoff_active?
      assert_equal "handoff_active", conversation.status.slug
      assert conversation.conversation_state["ready_for_human_followup"]
    end

    test "failed reply does not use up the first reply disclaimer" do
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "price?")
      assert_raises(MetaGraph::Error) { run_turn_with_failing_send(inbound) }

      reply = ProcessAiTurn.new(inbound_message: inbound, account: connected_account)
        .send(:append_first_ai_message_disclaimer, "Thanks.")

      assert_includes reply, ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER
    end

    private

    def run_turn_with_failing_send(inbound)
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "Which item do you mean?", "extracted_facts" => {}, "llm_metadata" => {} }
      end
      graph = Object.new
      graph.define_singleton_method(:post_json) { |*, **| raise MetaGraph::Error, "token expired" }

      Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
        MetaGraph::Client.stub(:new, ->(**) { graph }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end
    end

    def ready_for_handoff_state
      InstagramConversation.default_conversation_state.merge(
        "conversation_kind" => "product_intake",
        "product_reference_type" => "external_link",
        "product_reference_value" => "https://www.example.co.uk/item",
        "buyer_intent_strength" => "strong",
        "customer_details" => { "phone" => "+923000000000", "city" => "Karachi", "size" => nil, "variation" => nil }
      )
    end

    def create_conversation!
      contact = InstagramContact.create!(ig_scoped_user_id: "dm-turn-user")
      status = InstagramConversation.status_by_slug!("active")
      InstagramConversation.create!(
        instagram_contact: contact,
        status: status,
        disposition: status.dispositions.active.find_by(slug: "general")
      )
    end

    def create_message!(conversation:, direction:, role:, content:)
      InstagramMessage.create!(
        instagram_contact: conversation.instagram_contact,
        instagram_conversation: conversation,
        direction: direction,
        role: role,
        platform_message_id: "mid-#{SecureRandom.hex(4)}",
        content: content,
        status: InstagramMessage.status_by_slug!(direction == "inbound" ? "message_received" : "message_sent"),
        received_at: direction == "inbound" ? Time.current : nil,
        sent_at: direction == "outbound" ? Time.current : nil,
        payload: {}
      )
    end
  end
end
