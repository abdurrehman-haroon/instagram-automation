require "test_helper"

module Messaging
  module Batching
    class ReplyHoldTest < ActiveSupport::TestCase
      Message = Struct.new(:customer_text, :message_type, :created_at)

      setup { DmSetting.current.update!(photo_wait_seconds: 8) }

      test "holds a message that points at an item not sent yet, or a bare hi" do
        [ "how much is this?", "is ki price?", "yeh kitne ka hai?", "یہ کتنے کا ہے؟", "hi", "AOA!" ].each do |text|
          assert_in_delta 8, seconds_held(batch(text)), 0.01, text
        end
      end

      test "sends straight away when the item is there or nothing points at one" do
        assert_nil seconds_held(batch("how much is this?", image_urls: [ "https://cdn.example.com/photo.jpg" ]))
        assert_nil seconds_held(batch("how much is this?", links: [ "https://www.example.co.uk/item" ]))
        assert_nil seconds_held(batch("how much is this?", earlier_type: "shared_post"))
        assert_nil seconds_held(batch("is delivery free?"))
        assert_nil seconds_held(batch("hi how much is delivery to Lahore?"))
      end

      test "a wait of 0 never holds" do
        DmSetting.current.update!(photo_wait_seconds: 0)

        assert_nil seconds_held(batch("how much is this?"))
      end

      test "stops holding as soon as a newer message arrives" do
        checks = 0
        started = Time.current

        ReplyHold.new(batch: batch("how much is this?")).wait { (checks += 1) == 2 }

        assert_equal 2, checks
        assert_operator Time.current - started, :<, 2
      end

      private

      def seconds_held(batch)
        hold_until = ReplyHold.new(batch: batch).hold_until
        hold_until && hold_until - batch.latest_message.created_at
      end

      def batch(text, image_urls: [], links: [], earlier_type: nil)
        now = Time.current
        messages = [ Message.new(text, "text", now) ]
        messages.unshift(Message.new(nil, earlier_type, now)) if earlier_type
        InboundBatchBuilder::Batch.new(messages: messages, image_urls: image_urls, shared_content: [], external_product_links: links,
          latest_message: messages.last)
      end
    end
  end
end
