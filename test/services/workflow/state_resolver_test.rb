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

    test "saves instagram story reply reference without asking for product again" do
      state = InstagramConversation.default_conversation_state
      message = InstagramMessage.new(content: "i want this", payload: {})
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(
        messages: [ message ],
        shared_content: [
          {
            "content_type" => "reply",
            "title" => "Instagram story reply reference",
            "asset_url" => "https://instagram.com/stories/faradini/123",
            "source_attachment_types" => [ "reply_to" ]
          }
        ],
        external_product_links: [],
        assistant_input: "Inbound item 1:\nCustomer text: i want this\nShared content type: reply\nShared content title: Instagram story reply reference",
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
      resolver = StateResolver.new(
        current_state: state,
        classification: classification,
        latest_message: message,
        batch: batch
      )

      plan = resolver.plan
      new_state = resolver.apply(extracted_facts: { "intent" => "product_intake" })

      assert_equal "acknowledge_reference_wait_for_intent", plan.fetch("reply_objective")
      assert_equal "instagram_reference", new_state.fetch("product_reference_type")
      assert_equal "https://instagram.com/stories/faradini/123", new_state.fetch("product_reference_value")
      assert_equal "instagram", new_state.dig("product_reference_metadata", "source")
      assert_equal "message_reply", new_state.dig("product_reference_metadata", "route")
      assert_equal "reply", new_state.dig("product_reference_metadata", "content_type")
      assert_equal "https://instagram.com/stories/faradini/123", new_state.dig("product_reference_metadata", "asset_url")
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

    test "skips phone and city collection when details already exist in state" do
      state = InstagramConversation.default_conversation_state.merge(
        "conversation_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "product_reference_value" => "media-123",
        "buyer_intent_strength" => "strong",
        "customer_details" => {
          "phone" => "+923000000000",
          "city" => "Karachi",
          "size" => nil,
          "variation" => nil
        }
      )
      message = InstagramMessage.new(content: "proceed", payload: {})
      resolver = StateResolver.new(
        current_state: state,
        classification: product_classification(buyer_intent_strength: "strong"),
        latest_message: message,
        batch: batch_for(message)
      )

      plan = resolver.plan

      assert_equal "confirm_human_followup", plan.fetch("reply_objective")
      assert_nil plan.fetch("next_required_detail")
      assert_equal "ready_for_human", plan.fetch("stage")
    end

    test "preserves non uk external link after customer supplies phone on later turn" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_phone",
        "conversation_kind" => "product_intake",
        "product_reference_type" => "external_link",
        "product_reference_value" => amazon_url,
        "uk_link_request_count" => 1,
        "buyer_intent_strength" => "strong",
        "intake_path" => "custom_order"
      )
      message = InstagramMessage.new(content: "0300 0000000", payload: {})
      resolver = StateResolver.new(
        current_state: state,
        classification: unclear_classification,
        latest_message: message,
        batch: batch_for(message)
      )

      plan = resolver.plan
      new_state = resolver.apply(
        extracted_facts: {
          "intent" => "unclear",
          "phone" => "+923000000000"
        }
      )

      assert_equal "collect_city", plan.fetch("reply_objective")
      assert_equal "product_intake", plan.fetch("conversation_kind")
      assert_equal "custom_order", plan.fetch("intake_path")
      assert_equal "external_link", new_state.fetch("product_reference_type")
      assert_equal amazon_url, new_state.fetch("product_reference_value")
      assert_equal "product_intake", new_state.fetch("conversation_kind")
      assert_equal "needs_city", new_state.fetch("stage")
      assert_equal "needs_customer_details", new_state.fetch("routing_status")
      assert_equal "city", new_state.fetch("last_asked_detail")
    end

    test "repairs url that was previously mislabeled as text reference" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_product_reference",
        "conversation_kind" => "unclear",
        "product_reference_type" => "text_reference",
        "product_reference_value" => amazon_url,
        "uk_link_request_count" => 1,
        "customer_details" => {
          "phone" => "+923000000000",
          "city" => nil,
          "size" => nil,
          "variation" => nil
        },
        "buyer_intent_strength" => "strong",
        "intake_path" => "unknown"
      )
      message = InstagramMessage.new(content: "phone number", payload: {})
      resolver = StateResolver.new(
        current_state: state,
        classification: unclear_classification,
        latest_message: message,
        batch: batch_for(message)
      )

      new_state = resolver.apply(extracted_facts: { "intent" => "unclear" })

      assert_equal "external_link", new_state.fetch("product_reference_type")
      assert_equal amazon_url, new_state.fetch("product_reference_value")
      assert_equal "product_intake", new_state.fetch("conversation_kind")
      assert_equal "custom_order", new_state.fetch("intake_path")
      assert_equal "needs_city", new_state.fetch("stage")
      assert_equal "needs_customer_details", new_state.fetch("routing_status")
    end

    test "conversation state normalization repairs text reference urls" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"

      state = InstagramConversation.normalize_conversation_state(
        "conversation_kind" => "unclear",
        "product_reference_type" => "text_reference",
        "product_reference_value" => amazon_url,
        "intake_path" => "unknown"
      )

      assert_equal "product_intake", state.fetch("conversation_kind")
      assert_equal "external_link", state.fetch("product_reference_type")
      assert_equal amazon_url, state.fetch("product_reference_value")
      assert_equal "custom_order", state.fetch("intake_path")
    end

    test "does not ask for product reference again when customer says no uk link" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"
      state = InstagramConversation.default_conversation_state.merge(
        "conversation_kind" => "product_intake",
        "product_reference_type" => "external_link",
        "product_reference_value" => amazon_url,
        "uk_link_request_count" => 1,
        "intake_path" => "custom_order"
      )
      message = InstagramMessage.new(content: "i dont have uk link", payload: {})
      batch = batch_for(message)
      resolver = StateResolver.new(
        current_state: state,
        classification: IntentClassifier.new(batch: batch).call,
        latest_message: message,
        batch: batch
      )

      plan = resolver.plan

      assert_equal "acknowledge_reference_wait_for_intent", plan.fetch("reply_objective")
      assert_equal "needs_buyer_intent", plan.fetch("stage")
      assert_nil plan.fetch("next_required_detail")
    end

    test "non negative checkpoint reply after product reference collects phone" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_buyer_intent",
        "conversation_kind" => "product_intake",
        "product_reference_type" => "external_link",
        "product_reference_value" => amazon_url,
        "uk_link_request_count" => 1,
        "buyer_intent_strength" => "none",
        "intake_path" => "custom_order",
        "last_objective" => "acknowledge_reference_wait_for_intent",
        "last_plan_reason" => "usable_reference_without_strong_buyer_intent",
        "routing_status" => "human_review_recommended",
        "human_review_recommended" => true
      )
      message = InstagramMessage.new(content: "sounds good", payload: {})
      resolver = StateResolver.new(
        current_state: state,
        classification: unclear_classification,
        latest_message: message,
        batch: batch_for(message)
      )

      plan = resolver.plan
      new_state = resolver.apply(extracted_facts: { "intent" => "unclear", "faq_topic" => "none" })

      assert_equal "collect_phone", plan.fetch("reply_objective")
      assert_equal "needs_phone", plan.fetch("stage")
      assert_equal "phone", plan.fetch("next_required_detail")
      assert_equal "strong", new_state.fetch("buyer_intent_strength")
      assert_equal "needs_phone", new_state.fetch("stage")
      assert_equal "needs_customer_details", new_state.fetch("routing_status")
      assert_empty new_state.fetch("faq_topics_asked")
    end

    test "explicit negative checkpoint reply soft closes instead of collecting phone" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_buyer_intent",
        "conversation_kind" => "product_intake",
        "product_reference_type" => "external_link",
        "product_reference_value" => amazon_url,
        "uk_link_request_count" => 1,
        "last_objective" => "acknowledge_reference_wait_for_intent",
        "last_plan_reason" => "usable_reference_without_strong_buyer_intent",
        "intake_path" => "custom_order"
      )
      message = InstagramMessage.new(content: "nahi chahiye dont proceed", payload: {})
      resolver = StateResolver.new(
        current_state: state,
        classification: unclear_classification,
        latest_message: message,
        batch: batch_for(message)
      )

      plan = resolver.plan
      new_state = resolver.apply(extracted_facts: { "intent" => "unclear" })

      assert_equal "soft_close", plan.fetch("reply_objective")
      assert_equal "soft_closed", plan.fetch("stage")
      assert_equal "none", new_state.fetch("buyer_intent_strength")
      assert_equal "soft_closed", new_state.fetch("stage")
      assert_equal "soft_closed", new_state.fetch("routing_status")
    end

    test "faq at buyer intent checkpoint is answered before intake continues" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_buyer_intent",
        "conversation_kind" => "product_intake",
        "product_reference_type" => "external_link",
        "product_reference_value" => amazon_url,
        "uk_link_request_count" => 1,
        "last_objective" => "acknowledge_reference_wait_for_intent",
        "last_plan_reason" => "usable_reference_without_strong_buyer_intent",
        "intake_path" => "custom_order"
      )
      message = InstagramMessage.new(content: "delivery charges kya hain?", payload: {})
      batch = batch_for(message)
      resolver = StateResolver.new(
        current_state: state,
        classification: IntentClassifier.new(batch: batch).call,
        latest_message: message,
        batch: batch
      )

      plan = resolver.plan

      assert_equal "answer_faq_and_intake", plan.fetch("reply_objective")
      assert_equal "needs_buyer_intent", plan.fetch("stage")
    end

    test "price faq at phone checkpoint is answered before phone is requested again" do
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_phone",
        "conversation_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "product_reference_value" => "18100000000000001",
        "buyer_intent_strength" => "strong",
        "intake_path" => "instagram_item"
      )
      message = InstagramMessage.new(content: "what is the price for this", payload: {})
      batch = batch_for(message)
      resolver = StateResolver.new(
        current_state: state,
        classification: IntentClassifier.new(batch: batch).call,
        latest_message: message,
        batch: batch
      )

      plan = resolver.plan

      assert_equal "answer_faq_and_intake", plan.fetch("reply_objective")
      assert_equal "phone", plan.fetch("next_required_detail")
      assert_equal "phone", plan.fetch("allowed_question_topic")
      assert_equal "needs_phone", plan.fetch("stage")
      assert_equal "faq_answered_before_missing_phone", plan.fetch("plan_reason")
    end

    test "price faq at city checkpoint is answered before city is requested again" do
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_city",
        "conversation_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "product_reference_value" => "18100000000000001",
        "buyer_intent_strength" => "strong",
        "intake_path" => "instagram_item",
        "customer_details" => {
          "phone" => "+923000000000",
          "city" => nil,
          "size" => nil,
          "variation" => nil
        }
      )
      message = InstagramMessage.new(content: "price bata dein", payload: {})
      batch = batch_for(message)
      resolver = StateResolver.new(
        current_state: state,
        classification: IntentClassifier.new(batch: batch).call,
        latest_message: message,
        batch: batch
      )

      plan = resolver.plan

      assert_equal "answer_faq_and_intake", plan.fetch("reply_objective")
      assert_equal "city", plan.fetch("next_required_detail")
      assert_equal "city", plan.fetch("allowed_question_topic")
      assert_equal "needs_city", plan.fetch("stage")
      assert_equal "faq_answered_before_missing_city", plan.fetch("plan_reason")
    end

    test "ok after proceed prompt is not soft closed" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"
      state = InstagramConversation.default_conversation_state.merge(
        "stage" => "needs_buyer_intent",
        "conversation_kind" => "product_intake",
        "product_reference_type" => "external_link",
        "product_reference_value" => amazon_url,
        "uk_link_request_count" => 1,
        "last_objective" => "acknowledge_reference_wait_for_intent",
        "intake_path" => "custom_order"
      )
      message = InstagramMessage.new(content: "ok", payload: {})
      batch = batch_for(message)
      resolver = StateResolver.new(
        current_state: state,
        classification: IntentClassifier.new(batch: batch).call,
        latest_message: message,
        batch: batch
      )

      plan = resolver.plan

      assert_equal "collect_phone", plan.fetch("reply_objective")
      assert_equal "needs_phone", plan.fetch("stage")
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

    test "conversation defaults include workflow statuses and stage dispositions" do
      Status.ensure_conversation_defaults_for!

      assert InstagramConversation.statuses.exists?(slug: "needs_reference")
      assert InstagramConversation.statuses.exists?(slug: "needs_customer_details")
      assert InstagramConversation.statuses.exists?(slug: "human_review_recommended")
      assert InstagramConversation.statuses.exists?(slug: "ready_for_human_followup")
      assert InstagramConversation.statuses.exists?(slug: "handoff_active")
      assert InstagramConversation.statuses.exists?(slug: "soft_closed")

      needs_details = InstagramConversation.status_by_slug!("needs_customer_details")
      needs_reference = InstagramConversation.status_by_slug!("needs_reference")
      soft_closed = InstagramConversation.status_by_slug!("soft_closed")

      assert needs_details.dispositions.active.exists?(slug: "needs_phone")
      assert needs_details.dispositions.active.exists?(slug: "needs_city")
      assert needs_reference.dispositions.active.exists?(slug: "needs_product_reference")
      assert needs_reference.dispositions.active.exists?(slug: "needs_instagram_reference")
      assert soft_closed.dispositions.active.exists?(slug: "soft_closed")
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

    def unclear_classification
      {
        "primary_kind" => "unclear",
        "product_reference_type" => "none",
        "signals" => {
          "product_signal" => false,
          "buyer_intent_strength" => "none",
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
