require "test_helper"

class HandoffEligibilityTest < ActiveSupport::TestCase
  test "blocks handoff when checkpoint state is incomplete even if assistant is ready" do
    account = create_connected_account!
    contact, conversation = create_contact_and_conversation!
    conversation.update_sales_checkpoint_state!(
      conversation.sales_checkpoint_state.deep_merge(
        "product_reference_type" => "external_link",
        "product_reference_value" => "https://store.example/item",
        "commercial_checkpoints" => {
          "product_context_captured" => true,
          "pricing_discussed" => true,
          "delivery_discussed" => true,
          "charges_discussed" => true,
          "purchase_intent_confirmed" => true
        },
        "buyer_details" => {
          "phone_number_collected" => true,
          "phone_number_value" => "+923123456789",
          "city_status" => "missing",
          "city_value" => nil
        }
      )
    )

    batch = Instagram::Batching::InboundBatchBuilder::Batch.new(
      messages: [],
      shared_content: [],
      external_product_links: ["https://store.example/item"],
      assistant_input: "",
      last_message_id: nil,
      latest_message: nil,
      batch_cutoff: Time.current
    )

    result = Conversations::HandoffEligibility.new(
      conversation: conversation,
      account: account,
      business_content: account.business_content || InstagramAccountBusinessContent.new(instagram_account: account),
      inbound_batch: batch,
      llm_result: { "handoff_ready" => true },
      checkpoint_state: conversation.sales_checkpoint_state
    ).call

    assert_equal false, result["eligible"]
    assert_equal false, result.dig("checks", "collect_city")
    assert_equal true, result.dig("checks", "assistant_handoff_ready")
  end

  test "allows account flow to relax non-required checkpoints" do
    account = create_connected_account!
    contact, conversation = create_contact_and_conversation!
    conversation.update_sales_checkpoint_state!(
      conversation.sales_checkpoint_state.deep_merge(
        "product_reference_type" => "external_link",
        "product_reference_value" => "https://store.example/item",
        "commercial_checkpoints" => {
          "product_context_captured" => true,
          "pricing_discussed" => true,
          "delivery_discussed" => true,
          "charges_discussed" => true,
          "purchase_intent_confirmed" => true
        },
        "buyer_details" => {
          "phone_number_collected" => true,
          "phone_number_value" => "+923123456789",
          "city_status" => "missing",
          "city_value" => nil
        }
      )
    )

    flow_definition = {
      "name" => "Relaxed Flow",
      "slug" => "relaxed_flow",
      "checkpoints" => [
        { "slug" => "capture_product_context", "required_for_handoff" => true },
        { "slug" => "discuss_pricing", "required_for_handoff" => true },
        { "slug" => "discuss_delivery", "required_for_handoff" => true },
        { "slug" => "discuss_charges", "required_for_handoff" => true },
        { "slug" => "confirm_purchase_intent", "required_for_handoff" => true },
        { "slug" => "collect_phone", "required_for_handoff" => true },
        { "slug" => "collect_city", "required_for_handoff" => false },
        { "slug" => "handoff", "required_for_handoff" => false }
      ]
    }

    batch = Instagram::Batching::InboundBatchBuilder::Batch.new(
      messages: [],
      shared_content: [],
      external_product_links: ["https://store.example/item"],
      assistant_input: "",
      last_message_id: nil,
      latest_message: nil,
      batch_cutoff: Time.current
    )

    result = Conversations::HandoffEligibility.new(
      conversation: conversation,
      account: account,
      business_content: account.business_content || InstagramAccountBusinessContent.new(instagram_account: account),
      inbound_batch: batch,
      llm_result: { "handoff_ready" => true },
      checkpoint_state: conversation.sales_checkpoint_state,
      flow_definition: flow_definition
    ).call

    assert_equal true, result["eligible"]
    assert_equal false, result.dig("checks", "collect_city")
    assert_equal [
      "capture_product_context",
      "discuss_pricing",
      "discuss_delivery",
      "discuss_charges",
      "confirm_purchase_intent",
      "collect_phone"
    ], result["required_checkpoint_slugs"]
  end
end
