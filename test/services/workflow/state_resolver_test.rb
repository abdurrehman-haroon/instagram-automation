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
      assert_equal "needs_buyer_intent", new_state.fetch("stage")
      assert_equal "human_review_recommended", new_state.fetch("routing_status")
    end

    test "plans phone collection when buyer intent is strong and reference exists" do
      state = InstagramConversation.default_conversation_state.merge(
        "conversation_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "product_reference_value" => "media-123"
      )
      message = InstagramMessage.new(content: "I want to order", payload: {})
      resolver = StateResolver.new(
        current_state: state,
        classification: product_classification(buyer_intent_strength: "strong"),
        latest_message: message,
        batch: batch_for(message)
      )

      plan = resolver.plan

      assert_equal "collect_phone", plan.fetch("reply_objective")
      assert_equal "phone", plan.fetch("next_required_detail")
      assert_equal "needs_phone", plan.fetch("stage")
      assert_equal 1, plan.fetch("max_questions")
    end

    test "plans city collection when phone is supplied in the current batch" do
      state = InstagramConversation.default_conversation_state.merge(
        "conversation_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "product_reference_value" => "media-123"
      )
      message = InstagramMessage.new(content: "I want to order +923001234567", payload: {})
      resolver = StateResolver.new(
        current_state: state,
        classification: product_classification(buyer_intent_strength: "strong"),
        latest_message: message,
        batch: batch_for(message)
      )

      plan = resolver.plan

      assert_equal "collect_city", plan.fetch("reply_objective")
      assert_equal "city", plan.fetch("next_required_detail")
      assert_equal "needs_city", plan.fetch("stage")
    end

    test "syncs workflow stage to conversation status and disposition" do
      contact = InstagramContact.create!(ig_scoped_user_id: "stage-sync-user")
      active = InstagramConversation.status_by_slug!("active")
      conversation = InstagramConversation.create!(
        instagram_contact: contact,
        status: active,
        disposition: active.dispositions.active.find_by(slug: "general")
      )
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_phone",
        "conversation_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "product_reference_value" => "media-123",
        "buyer_intent_strength" => "strong",
        "routing_status" => "needs_customer_details",
        "human_review_recommended" => true
      )

      conversation.apply_workflow_status!(state: state)

      assert_equal "needs_customer_details", conversation.status.slug
      assert_equal "needs_phone", conversation.disposition.slug
    end

    private

    def product_classification(buyer_intent_strength:)
      {
        "primary_kind" => "product_intake",
        "product_reference_type" => "none",
        "signals" => {
          "product_signal" => true,
          "buyer_intent_strength" => buyer_intent_strength,
          "link_present" => false,
          "instagram_context_present" => false,
          "reference_clarity" => "none"
        }
      }
    end

    def batch_for(message)
      Messaging::Batching::InboundBatchBuilder::Batch.new(
        messages: [ message ],
        shared_content: [],
        external_product_links: [],
        assistant_input: message.content.to_s,
        last_message_id: nil,
        latest_message: message,
        batch_cutoff: Time.current
      )
    end
  end
end
