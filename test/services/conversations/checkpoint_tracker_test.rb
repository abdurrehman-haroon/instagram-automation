require "test_helper"

class CheckpointTrackerTest < ActiveSupport::TestCase
  test "tracks instagram shared content as the product reference" do
    create_connected_account!
    contact, conversation = create_contact_and_conversation!
    message = create_customer_message(
      conversation: conversation,
      contact: contact,
      content: "I want this bag",
      payload: {
        "shared_content" => [
          {
            "content_type" => "post",
            "media_id" => "181",
            "title" => "Bag"
          }
        ]
      }
    )

    batch = Instagram::Batching::InboundBatchBuilder::Batch.new(
      messages: [message],
      shared_content: Array(message.payload["shared_content"]),
      external_product_links: [],
      assistant_input: "I want this bag",
      last_message_id: message.id,
      latest_message: message,
      batch_cutoff: Time.current
    )

    state = Conversations::CheckpointTracker.new(
      conversation: conversation,
      inbound_batch: batch,
      llm_result: {
        "checkpoint_updates" => {
          "pricing_discussed" => false,
          "delivery_discussed" => false,
          "charges_discussed" => false,
          "purchase_intent_confirmed" => false
        }
      },
      buyer_details: conversation.sales_checkpoint_state["buyer_details"]
    ).call

    assert_equal "instagram_share", state["product_reference_type"]
    assert_equal "181", state["product_reference_value"]
    assert_equal true, state.dig("commercial_checkpoints", "product_context_captured")
    assert_equal "discuss_pricing", state.dig("assistant_state", "next_goal")
  end

  test "tracks external link as the product reference" do
    create_connected_account!
    contact, conversation = create_contact_and_conversation!
    message = create_customer_message(
      conversation: conversation,
      contact: contact,
      content: "Can you import this https://store.example/item-2",
      payload: {
        "external_product_links" => ["https://store.example/item-2"]
      }
    )

    batch = Instagram::Batching::InboundBatchBuilder::Batch.new(
      messages: [message],
      shared_content: [],
      external_product_links: ["https://store.example/item-2"],
      assistant_input: message.content,
      last_message_id: message.id,
      latest_message: message,
      batch_cutoff: Time.current
    )

    state = Conversations::CheckpointTracker.new(
      conversation: conversation,
      inbound_batch: batch,
      llm_result: {
        "checkpoint_updates" => {
          "pricing_discussed" => false,
          "delivery_discussed" => false,
          "charges_discussed" => false,
          "purchase_intent_confirmed" => false
        }
      },
      buyer_details: conversation.sales_checkpoint_state["buyer_details"]
    ).call

    assert_equal "external_link", state["product_reference_type"]
    assert_equal "https://store.example/item-2", state["product_reference_value"]
  end
end
