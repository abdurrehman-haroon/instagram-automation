require "test_helper"

module Workflow
  class StateResolverTest < ActiveSupport::TestCase
    test "a shared post is the product, whatever the model calls it" do
      state = resolve(shared: [ { "content_type" => "post", "asset_url" => "https://www.instagram.com/p/abc123/" } ],
        facts: { "product_reference" => "a dress" })

      assert_equal "instagram_reference", state["product_reference_type"]
      assert_equal "https://www.instagram.com/p/abc123/", state["product_reference_value"]
      assert_equal "post_share", state.dig("product_reference_metadata", "route")
      assert_equal "needs_buyer_intent", state["stage"]
    end

    test "a link stays the product when later messages only describe it" do
      link = "https://www.example.co.uk/item"
      first = resolve(links: [ link ])
      later = resolve(current: first, facts: { "product_reference" => "that one", "wants_to_buy" => "yes" })

      assert_equal link, later["product_reference_value"]
      assert_equal "needs_phone", later["stage"]
      assert_equal "needs_customer_details", later["routing_status"]
    end

    test "an item read from a newer screenshot replaces an older link, and stays when later described" do
      first = resolve(links: [ "https://www.example.co.uk/scarf" ])
      screenshot = resolve(current: first, facts: { "photo_item" => "Cashmere Lined Leather Gloves", "product_reference" => "gloves" })
      later = resolve(current: screenshot, facts: { "product_reference" => "that one" })

      assert_equal [ "text_reference", "Cashmere Lined Leather Gloves" ], screenshot.values_at("product_reference_type", "product_reference_value")
      assert_equal "Cashmere Lined Leather Gloves", later["product_reference_value"]
    end

    test "a described item counts as the product" do
      state = resolve(facts: { "product_reference" => "red leather bag", "wants_to_buy" => "yes" })

      assert_equal "text_reference", state["product_reference_type"]
      assert_equal "needs_phone", state["stage"]
    end

    test "a phone number counts as wanting to buy" do
      state = resolve(current: { "product_reference_type" => "text_reference", "product_reference_value" => "red leather bag" },
        details: { "phone_number" => "+923000000000" })

      assert_equal "strong", state["buyer_intent_strength"]
      assert_equal "needs_city", state["stage"]
      assert_not state["ready_for_human_followup"]
    end

    test "declining to buy closes politely and is not a ready lead" do
      state = resolve(
        current: { "product_reference_type" => "text_reference", "product_reference_value" => "red leather bag",
          "customer_details" => { "phone" => "+923000000000", "city" => "Karachi" }, "buyer_intent_strength" => "strong" },
        facts: { "wants_to_buy" => "no", "refused" => "purchase" }
      )

      assert_equal "soft_closed", state["stage"]
      assert_not state["ready_for_human_followup"]
    end

    test "a saved phone number alone is not news" do
      resolver = resolver_for(current: { "customer_details" => { "phone" => "+923000000000" } })

      assert_nil resolver.lead_level(resolver.call)
    end

    test "conversation state normalization repairs text reference urls" do
      amazon_url = "https://www.amazon.com/ASUS-ROG-Strix-Gaming-Laptop/dp/B0DZZWMB2L"

      state = InstagramConversation.normalize_conversation_state(
        "conversation_kind" => "unclear",
        "product_reference_type" => "text_reference",
        "product_reference_value" => amazon_url,
        "intake_path" => "unknown"
      )

      assert_not state.key?("intake_path"), "keys from older designs are dropped"

      assert_equal "product_intake", state.fetch("conversation_kind")
      assert_equal "external_link", state.fetch("product_reference_type")
      assert_equal amazon_url, state.fetch("product_reference_value")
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

    def resolve(**options)
      resolver_for(**options).call
    end

    def resolver_for(current: {}, shared: [], links: [], details: {}, facts: {})
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(messages: [], shared_content: shared, external_product_links: links)
      StateResolver.new(current_state: current, batch: batch, details: details, facts: facts)
    end
  end
end
