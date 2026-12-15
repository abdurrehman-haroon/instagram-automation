require "test_helper"

module Handoffs
  class SummaryBuilderTest < ActiveSupport::TestCase
    test "includes structured instagram product reference in buyer handoff summary" do
      conversation = create_conversation!
      state = InstagramConversation.default_conversation_state.merge(
        "conversation_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "product_reference_value" => "https://instagram.com/stories/faradini/123",
        "product_reference_metadata" => {
          "source" => "instagram",
          "route" => "story_reply",
          "content_type" => "story",
          "media_id" => "story-123",
          "asset_url" => "https://instagram.com/stories/faradini/123",
          "title" => "Instagram story",
          "source_attachment_types" => [ "story" ]
        }
      )

      summary = SummaryBuilder.new(conversation: conversation, conversation_state: state).call
      reference = summary.fetch("product_reference")

      assert_equal "https://instagram.com/stories/faradini/123", summary.fetch("product")
      assert_equal "instagram_reference", reference.fetch("type")
      assert_equal "instagram", reference.fetch("source")
      assert_equal "story_reply", reference.fetch("route")
      assert_equal "Instagram Story Reply", reference.fetch("route_label")
      assert_equal "story", reference.fetch("content_type")
      assert_equal "story-123", reference.fetch("media_id")
      assert_equal "https://instagram.com/stories/faradini/123", reference.fetch("asset_url")
      assert_equal "Instagram story", reference.fetch("primary_text")
      assert_equal "Story - Media ID story-123", reference.fetch("secondary_text")
      assert_equal "Open story asset", reference.fetch("action_label")
      assert_equal "https://instagram.com/stories/faradini/123", reference.fetch("preview_url")
      assert_equal [ "story" ], reference.fetch("source_attachment_types")
    end

    test "lists the prices read from the customer's links" do
      conversation = create_conversation!
      state = InstagramConversation.default_conversation_state.merge("custom_order_prices" => [
        { "link" => "https://shop.example.co.uk/lipstick", "found" => true, "name" => "Matte Lipstick", "amount" => "34.00", "currency" => "GBP" },
        { "link" => "https://shop.example.com/sneakers", "found" => true, "name" => nil, "amount" => "99.00", "currency" => "USD" },
        { "link" => nil, "found" => true, "name" => "Leather Tote", "amount" => "45.00", "currency" => "GBP", "source" => "screenshot" }
      ])

      summary = SummaryBuilder.new(conversation: conversation, conversation_state: state).call

      assert_equal [ "Matte Lipstick: £34.00 (https://shop.example.co.uk/lipstick)", "Item: USD 99.00 (https://shop.example.com/sneakers)",
        "Leather Tote: £45.00 (from a screenshot)" ],
        summary.fetch("website_prices")
    end

    test "recent messages are newest first in buyer handoff summary" do
      conversation = create_conversation!
      old_message = create_message!(
        conversation: conversation,
        content: "old handoff message",
        received_at: 2.hours.ago
      )
      new_message = create_message!(
        conversation: conversation,
        content: "new handoff message",
        received_at: 1.hour.ago
      )

      summary = SummaryBuilder.new(conversation: conversation).call

      assert_equal [ new_message.summary, old_message.summary ], summary.fetch("recent_messages").map { |message| message.fetch("summary") }
    end

    private

    def create_conversation!
      contact = InstagramContact.create!(ig_scoped_user_id: "handoff-summary-user")
      status = InstagramConversation.status_by_slug!("active")
      InstagramConversation.create!(
        instagram_contact: contact,
        status: status,
        disposition: status.dispositions.active.find_by(slug: "general")
      )
    end

    def create_message!(conversation:, content:, received_at:)
      InstagramMessage.create!(
        instagram_contact: conversation.instagram_contact,
        instagram_conversation: conversation,
        direction: "inbound",
        role: "customer",
        platform_message_id: "mid-#{SecureRandom.hex(4)}",
        content: content,
        status: InstagramMessage.status_by_slug!("message_received"),
        received_at: received_at
      )
    end
  end
end
