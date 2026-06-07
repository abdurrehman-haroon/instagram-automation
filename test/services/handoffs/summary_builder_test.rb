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
  end
end
