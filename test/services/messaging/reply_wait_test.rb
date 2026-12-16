require "test_helper"

module Messaging
  module Batching
    class ReplyWaitTest < ActiveSupport::TestCase
      test "waits less for a complete message and more for the start of one" do
        {
          "do you deliver?" => 2,
          "my number is 03000000000" => 2,
          "I want this https://www.example.co.uk/item" => 2,
          "i want the red one" => 4,
          "hi" => 8,
          "AOA!" => 8,
          "https://www.example.co.uk/item" => 8,
          "" => 8
        }.each do |text, seconds|
          assert_equal seconds, wait_for(text), text
        end
      end

      test "waits as long as allowed for an item the message points at" do
        [ "how much is this?", "is ki price?", "yeh kitne ka hai?", "یہ کتنے کا ہے؟", "price for these gloves?" ].each do |text|
          assert_equal 15, wait_for(text), text
        end
        assert_equal 2, wait_for("how much is this?", item_sent: true), "the photo came first"
        assert_equal 2, wait_for("how much is this? https://www.example.co.uk/item"), "the link is in the message"
        assert_equal 2, wait_for("is delivery free?"), "is alone does not point at anything"
      end

      test "never waits past the maximum from the first unanswered message" do
        assert_equal 1, wait_for("hi", first_unanswered_ago: 14)
      end

      private

      def wait_for(text, first_unanswered_ago: 0, item_sent: false)
        now = Time.current
        ReplyWait.new.answer_at(text: text, first_unanswered_at: now - first_unanswered_ago, item_sent: item_sent, now: now) - now
      end
    end
  end
end
