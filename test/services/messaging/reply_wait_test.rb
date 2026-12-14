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

      test "never waits past the maximum from the first unanswered message" do
        assert_equal 1, wait_for("hi", first_unanswered_ago: 14)
      end

      private

      def wait_for(text, first_unanswered_ago: 0)
        now = Time.current
        ReplyWait.new.answer_at(text: text, first_unanswered_at: now - first_unanswered_ago, now: now) - now
      end
    end
  end
end
