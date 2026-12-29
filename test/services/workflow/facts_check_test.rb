require "test_helper"

module Workflow
  class FactsCheckTest < ActiveSupport::TestCase
    Message = Struct.new(:customer_text)

    test "a price question alone is not wanting to buy" do
      [ "price?", "how much is this?", "is ki price kya hai", "yeh kitne ka hai?", "اس کی قیمت؟" ].each do |text|
        assert_equal "unclear", check(text, { "wants_to_buy" => "yes" })["wants_to_buy"], text
      end
    end

    test "a price question does not pick an item to order either" do
      facts = check("price?", { "wants_to_buy" => "unclear", "wants_items" => [ 1 ] })

      assert_empty facts["wants_items"]
      assert_equal [ 2 ], check("I want this one, price?", { "wants_to_buy" => "yes", "wants_items" => [ 2 ] })["wants_items"]
    end

    test "asking whether we have an item is not wanting to buy" do
      [ "do you have black wool gloves?", "cashmere scarf mil jayega?", "is this available?" ].each do |text|
        assert_equal "unclear", check(text, { "wants_to_buy" => "yes" })["wants_to_buy"], text
      end
    end

    test "wanting it stays wanting it, with or without a question" do
      [ "I want this, price?", "mujhe yeh chahiye kitne ka hai", "I want to order this", "مجھے یہ چاہیے",
        "can you get it? I want to order", "do you have it? I need one" ].each do |text|
        assert_equal "yes", check(text, { "wants_to_buy" => "yes" })["wants_to_buy"], text
      end
    end

    test "a city in a delivery question is not their city" do
      [ "do you deliver to Lahore?", "Lahore mein delivery hoti hai?", "delivery to karachi kitne din?" ].each do |text|
        assert_nil check(text, { "city" => "Lahore" })["city"], text
      end
    end

    test "a city they say is theirs stays" do
      [ "I live in Lahore, do you deliver?", "main Lahore se hoon", "Lahore", "pindi", "لاہور" ].each do |text|
        city = text == "pindi" ? "Rawalpindi" : "Lahore"
        assert_equal city, check(text, { "city" => city })["city"], text
      end
    end

    test "a city or address that these messages don't give is dropped: it came from the history" do
      facts = check("yes I want it", { "city" => "Lahore", "address" => "House 1, Street 2, Model Town" })

      assert_nil facts["city"]
      assert_nil facts["address"]
      assert_equal "House 1 street 2 Model Town",
        check("deliver to house 1 street 2 model town", { "address" => "House 1 street 2 Model Town" })["address"]
    end

    test "the word null is no value" do
      facts = check("hi", { "address" => "null", "photo_currency" => "NULL", "city" => "Lahore", "refused" => "none" })

      assert_nil facts["address"]
      assert_nil facts["photo_currency"]
      assert_equal "none", facts["refused"], "none is a real answer here"
    end

    test "a detail counts as asked only if the reply mentions it" do
      assert_equal "none", check("price?", { "asked" => "city" }, reply: "Would you like to order it?")["asked"]
      assert_equal "city", check("ok", { "asked" => "city" }, reply: "Which city should we deliver to?")["asked"]
      assert_equal "phone", check("ok", { "asked" => "phone" }, reply: "Apna WhatsApp number bhej dein.")["asked"]
      assert_equal "address", check("ok", { "asked" => "address" }, reply: "اپنا پورا ڈیلیوری ایڈریس بھیج دیں۔")["asked"]
    end

    test "a photo price written only in the reply is taken from it" do
      facts = check("how much is this?", { "photo_item" => "Wool Scarf", "photo_price" => nil }, reply: "The Wool Scarf is £35.00.")
      assert_equal [ "35.00", "GBP" ], facts.values_at("photo_price", "photo_currency")

      two = check("how much?", { "photo_item" => "Wool Scarf", "photo_price" => nil }, reply: "It was £50, now £35.00.")
      assert_nil two["photo_price"], "two prices: can't tell which"

      no_item = check("how much?", { "photo_price" => nil }, reply: "Delivery is £4.50.")
      assert_nil no_item["photo_price"]
    end

    private

    def check(text, facts, reply: nil)
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(messages: [ Message.new(text) ])
      FactsCheck.new(facts: facts.dup, batch: batch, reply_text: reply).call
    end
  end
end
