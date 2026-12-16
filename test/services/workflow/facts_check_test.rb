require "test_helper"

module Workflow
  class FactsCheckTest < ActiveSupport::TestCase
    Message = Struct.new(:customer_text)

    test "a price question alone is not wanting to buy" do
      [ "price?", "how much is this?", "is ki price kya hai", "yeh kitne ka hai?", "اس کی قیمت؟" ].each do |text|
        assert_equal "unclear", check(text, "wants_to_buy" => "yes")["wants_to_buy"], text
      end
    end

    test "wanting it stays wanting it, with or without a price question" do
      [ "I want this, price?", "mujhe yeh chahiye kitne ka hai", "I want to order this", "مجھے یہ چاہیے" ].each do |text|
        assert_equal "yes", check(text, "wants_to_buy" => "yes")["wants_to_buy"], text
      end
    end

    test "a city in a delivery question is not their city" do
      [ "do you deliver to Lahore?", "Lahore mein delivery hoti hai?", "delivery to karachi kitne din?" ].each do |text|
        assert_nil check(text, "city" => "Lahore")["city"], text
      end
    end

    test "a city they say is theirs stays" do
      [ "I live in Lahore, do you deliver?", "main Lahore se hoon", "Karachi" ].each do |text|
        assert_equal "Lahore", check(text, "city" => "Lahore")["city"], text
      end
    end

    private

    def check(text, facts)
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(messages: [ Message.new(text) ])
      FactsCheck.new(facts: facts.dup, batch: batch).call
    end
  end
end
