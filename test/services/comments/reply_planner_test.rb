require "test_helper"

module Comments
  class ReplyPlannerTest < ActiveSupport::TestCase
    test "does not reply to compliments or chatter" do
      [
        "So happy with this!", "Love the colours", "Best sellers ever", "Great show", "Beautiful",
        "Mashallah gorgeous", "what a beauty", "kya baat hai", "thanks", "my sister's favourite", "🔥🔥", "ماشاءاللہ خوبصورت"
      ].each { |text| assert_not plan(text)["should_reply"], "should not reply to #{text.inspect}" }
    end

    test "replies to questions and buying signals" do
      [
        "price?", "Price", "prices plz", "priceee", "PP", "5000rs", "Love this, price", "dc", "delivery to Lahore",
        "is it available", "how to order", "kitne ka hai", "beautiful! is this real?", "قیمت", "ڈلیوری", "یہ کیا ہے؟"
      ].each { |text| assert plan(text)["should_reply"], "should reply to #{text.inspect}" }
    end

    test "asks for the city only when delivery is mentioned" do
      assert_includes plan("shipping charges")["reply_text"], "your city"
      assert_includes plan("price")["reply_text"], "size/variation"
      assert_not_includes plan("is it available")["reply_text"], "your city"
    end

    private

    def plan(text)
      ReplyPlanner.new(comment_text: text).call
    end
  end
end
