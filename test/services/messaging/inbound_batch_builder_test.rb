require "test_helper"

module Messaging
  module Batching
    class InboundBatchBuilderTest < ActiveSupport::TestCase
      test "assistant input includes shared content asset url" do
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

        batch = InboundBatchBuilder.new(conversation: conversation, batch_cutoff: Time.current).call

        assert_includes batch.assistant_input, "Shared content type: post"
        assert_includes batch.assistant_input, "Shared content title: this is a test post"
        assert_includes batch.assistant_input, "Shared content media id: 18100000000000002"
        assert_includes batch.assistant_input, "Shared content asset url: #{post_url}"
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
