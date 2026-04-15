require "test_helper"

class HandoffSummaryBuilderTest < ActiveSupport::TestCase
  test "includes product reference and buyer details in the summary" do
    account = create_connected_account!
    contact, conversation = create_contact_and_conversation!
    contact.update!(phone_number: "+923123456789", city: "Karachi")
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
          "city_status" => "collected",
          "city_value" => "Karachi"
        }
      )
    )

    message = create_customer_message(conversation: conversation, contact: contact, content: "Ready to order")
    batch = Instagram::Batching::InboundBatchBuilder::Batch.new(
      messages: [message],
      shared_content: [],
      external_product_links: ["https://store.example/item"],
      assistant_input: message.content,
      last_message_id: message.id,
      latest_message: message,
      batch_cutoff: Time.current
    )

    summary = Conversations::HandoffSummaryBuilder.new(
      conversation: conversation,
      account: account,
      inbound_batch: batch,
      llm_result: {
        "intent" => "high_intent_buyer",
        "handoff_ready" => true,
        "next_goal" => "handoff",
        "contact_request" => {},
        "checkpoint_updates" => {}
      },
      eligibility: {
        "shared_content" => [],
        "external_product_links" => ["https://store.example/item"],
        "checks" => { "assistant_handoff_ready" => true }
      }
    ).call

    assert_equal "external_link", summary.dig("product_reference", "type")
    assert_equal "https://store.example/item", summary.dig("product_reference", "value")
    assert_equal "+923123456789", summary.dig("customer", "phone_number")
    assert_equal "Karachi", summary.dig("customer", "city")
    assert_equal "collected", summary.dig("buyer_details", "city_status")
  end
end
