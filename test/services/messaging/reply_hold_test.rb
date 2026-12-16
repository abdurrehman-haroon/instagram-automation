require "test_helper"

module Messaging
  module Batching
    class ReplyHoldTest < ActiveSupport::TestCase
      setup do
        DmSetting.current.update!(photo_wait_seconds: 8)
        contact = InstagramContact.create!(ig_scoped_user_id: "reply-hold-user")
        status = InstagramConversation.status_by_slug!("active")
        @conversation = InstagramConversation.create!(instagram_contact: contact, status: status,
          disposition: status.dispositions.active.find_by(slug: "general"))
      end

      test "waits for an item a message points at, or after a bare hi" do
        [ "how much is this?", "is ki price?", "yeh kitne ka hai?", "یہ کتنے کا ہے؟", "hi", "AOA!" ].each do |text|
          assert_in_delta 8, seconds_held(batch(text)), 0.01, text
        end
      end

      test "doesn't wait when the item is there or nothing points at one" do
        assert_nil seconds_held(batch("how much is this?", image_urls: [ "https://cdn.example.com/photo.jpg" ]))
        assert_nil seconds_held(batch("how much is this?", links: [ "https://www.example.co.uk/item" ]))
        assert_nil seconds_held(batch("is delivery free?"))
        assert_nil seconds_held(batch("hi how much is delivery to Lahore?"))
      end

      test "doesn't wait when an item came in the last few minutes, since this can mean that one" do
        message!("https://www.example.co.uk/item", created_at: 2.minutes.ago)
        assert_nil seconds_held(batch("how much is this?"))
      end

      test "an item from long ago doesn't count" do
        message!(nil, type: "image", created_at: 1.hour.ago)
        assert_in_delta 8, seconds_held(batch("how much is this?")), 0.01
      end

      test "a wait of 0 never holds" do
        DmSetting.current.update!(photo_wait_seconds: 0)

        assert_nil seconds_held(batch("how much is this?"))
      end

      test "stops waiting as soon as a newer message arrives" do
        checks = 0
        started = Time.current

        ReplyHold.new(batch: batch("how much is this?"), conversation: @conversation).wait { (checks += 1) == 2 }

        assert_equal 2, checks
        assert_operator Time.current - started, :<, 2
      end

      private

      def seconds_held(batch)
        hold_until = ReplyHold.new(batch: batch, conversation: @conversation).hold_until
        hold_until && hold_until - batch.latest_message.created_at
      end

      def batch(text, image_urls: [], links: [])
        message = message!(text)
        InboundBatchBuilder::Batch.new(messages: [ message ], image_urls: image_urls, shared_content: [], external_product_links: links,
          latest_message: message)
      end

      def message!(text, type: "text", created_at: Time.current)
        InstagramMessage.create!(instagram_contact: @conversation.instagram_contact, instagram_conversation: @conversation,
          direction: "inbound", role: "customer", platform_message_id: "mid-#{SecureRandom.hex(4)}", content: text,
          message_type: type, status: InstagramMessage.status_by_slug!("message_received"), received_at: created_at, created_at: created_at)
      end
    end
  end
end
