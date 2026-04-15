require "test_helper"

class InboundBatchBuilderTest < ActiveSupport::TestCase
  test "builds a batch with text and external links from coalesced inbound messages" do
    create_connected_account!
    contact, conversation = create_contact_and_conversation!

    create_customer_message(
      conversation: conversation,
      contact: contact,
      content: "Check this out https://store.example/item-1",
      payload: { "external_product_links" => ["https://store.example/item-1"] },
      received_at: 2.minutes.ago
    )
    create_customer_message(
      conversation: conversation,
      contact: contact,
      content: "I want this one too",
      payload: {},
      received_at: 1.minute.ago
    )

    batch = Instagram::Batching::InboundBatchBuilder.new(conversation: conversation, batch_cutoff: Time.current).call

    assert_equal 2, batch.messages.size
    assert_equal ["https://store.example/item-1"], batch.external_product_links
    assert_includes batch.assistant_input, "External product link: https://store.example/item-1"
  end
end
