require "test_helper"

module Workflow
  class StateResolverTest < ActiveSupport::TestCase
    test "saves instagram reference value from url when media id is missing" do
      state = InstagramConversation.default_conversation_state
      message = InstagramMessage.new(content: nil)
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(
        messages: [ message ],
        shared_content: [
          {
            "content_type" => "post",
            "title" => "Blue dress post",
            "asset_url" => "https://www.instagram.com/p/abc123/"
          }
        ],
        external_product_links: [],
        assistant_input: "",
        last_message_id: nil,
        latest_message: message,
        batch_cutoff: Time.current
      )
      classification = {
        "primary_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "signals" => {
          "product_signal" => true,
          "instagram_context_present" => true,
          "reference_clarity" => "usable",
          "link_present" => false
        }
      }

      new_state = StateResolver.new(
        current_state: state,
        classification: classification,
        latest_message: message,
        batch: batch
      ).apply(extracted_facts: { "intent" => "product_intake" })

      assert_equal "instagram_reference", new_state.fetch("product_reference_type")
      assert_equal "https://www.instagram.com/p/abc123/", new_state.fetch("product_reference_value")
      assert_equal "human_review_recommended", new_state.fetch("routing_status")
    end
  end
end
