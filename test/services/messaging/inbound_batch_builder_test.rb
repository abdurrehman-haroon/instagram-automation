require "test_helper"

module Messaging
  module Batching
    class InboundBatchBuilderTest < ActiveSupport::TestCase
      test "a post shared twice is one item" do
        conversation = create_conversation!
        post_url = "https://lookaside.fbsbx.com/ig_messaging_cdn/?asset_id=18100000000000002&signature=abc"
        create_message!(
          conversation: conversation,
          content: nil,
          payload: {
            "shared_content" => [
              {
                "content_type" => "post",
                "media_id" => "18100000000000002",
                "title" => "this is a test post",
                "asset_url" => post_url,
                "source_attachment_types" => [ "ig_post" ]
              }
            ]
          }
        )
        create_message!(
          conversation: conversation,
          content: nil,
          payload: {
            "shared_content" => [
              {
                "content_type" => "post",
                "media_id" => "18100000000000002",
                "title" => "this is a test post",
                "asset_url" => post_url,
                "source_attachment_types" => [ "ig_post" ]
              }
            ]
          }
        )

        batch = InboundBatchBuilder.new(conversation: conversation).call

        assert_equal 2, batch.messages.size
        assert_equal 1, batch.shared_content.size
        assert_equal "this is a test post", batch.shared_content.first["title"]
        assert_equal post_url, batch.shared_content.first["asset_url"]
      end

      private

      def create_conversation!
        contact = InstagramContact.create!(ig_scoped_user_id: "batch-builder-user")
        status = InstagramConversation.status_by_slug!("active")
        InstagramConversation.create!(
          instagram_contact: contact,
          status: status,
          disposition: status.dispositions.active.find_by(slug: "general")
        )
      end

      def create_message!(conversation:, content:, payload:)
        InstagramMessage.create!(
          instagram_contact: conversation.instagram_contact,
          instagram_conversation: conversation,
          direction: :inbound,
          role: :customer,
          platform_message_id: "mid-#{SecureRandom.hex(4)}",
          content: content,
          status: InstagramMessage.status_by_slug!("message_received"),
          received_at: Time.current,
          payload: payload
        )
      end
    end
  end
end
