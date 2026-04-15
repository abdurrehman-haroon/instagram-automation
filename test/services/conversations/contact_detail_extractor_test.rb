require "test_helper"
require "ostruct"

class ContactDetailExtractorTest < ActiveSupport::TestCase
  test "normalizes a pakistan phone number" do
    batch = Instagram::Batching::InboundBatchBuilder::Batch.new(
      messages: [OpenStruct.new(content: "My number is 03123456789", payload: {})],
      shared_content: [],
      external_product_links: [],
      assistant_input: "",
      last_message_id: 1,
      latest_message: nil,
      batch_cutoff: Time.current
    )

    result = Conversations::ContactDetailExtractor.new(inbound_batch: batch).call

    assert_equal "+923123456789", result["phone_number"]
    assert_equal true, result["phone_number_collected"]
    assert_equal false, result["phone_number_ambiguous"]
  end

  test "does not auto-persist when one message contains multiple phone numbers" do
    batch = Instagram::Batching::InboundBatchBuilder::Batch.new(
      messages: [OpenStruct.new(content: "Use 03123456789 or +923001112223", payload: {})],
      shared_content: [],
      external_product_links: [],
      assistant_input: "",
      last_message_id: 1,
      latest_message: nil,
      batch_cutoff: Time.current
    )

    result = Conversations::ContactDetailExtractor.new(inbound_batch: batch).call

    assert_nil result["phone_number"]
    assert_equal false, result["phone_number_collected"]
    assert_equal true, result["phone_number_ambiguous"]
  end

  test "resolves city from quick reply other" do
    batch = Instagram::Batching::InboundBatchBuilder::Batch.new(
      messages: [OpenStruct.new(content: "Other", payload: { "message" => { "quick_reply" => { "payload" => "CITY:Other" } } })],
      shared_content: [],
      external_product_links: [],
      assistant_input: "",
      last_message_id: 1,
      latest_message: nil,
      batch_cutoff: Time.current
    )

    result = Conversations::ContactDetailExtractor.new(inbound_batch: batch).call

    assert_equal "Other", result["city_value"]
    assert_equal "other", result["city_status"]
  end
end
