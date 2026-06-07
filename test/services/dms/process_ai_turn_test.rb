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

    private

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
