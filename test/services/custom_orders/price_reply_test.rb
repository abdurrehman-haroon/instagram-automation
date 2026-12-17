require "test_helper"

module CustomOrders
  class PriceReplyTest < ActiveSupport::TestCase
    LIPSTICK = { "link" => "https://www.shop.example.co.uk/lipstick", "found" => true, "name" => "Matte Lipstick", "amount" => "34.00", "currency" => "GBP" }.freeze
    COAT = { "link" => "https://coats.example.co.uk/wool", "found" => true, "name" => "Wool Coat", "amount" => "1299.99", "currency" => "GBP" }.freeze

    test "gives each item's price with the UK VAT in it" do
      reply = PriceReply.new(prices: [ LIPSTICK, COAT ], language: "english").call

      assert_equal <<~TEXT.chomp, reply
        Here are the prices on the website:
        • Matte Lipstick: £34.00 (£28.33 + £5.67 UK VAT)
        • Wool Coat: £1,299.99 (£1,083.32 + £216.67 UK VAT)
        Our team will send you the final price in rupees, with shipping to Pakistan.
      TEXT
    end

    test "asks for a screenshot when a price could not be read" do
      reply = PriceReply.new(prices: [ LIPSTICK, { "link" => "https://www.amazon.co.uk/dp/1", "found" => false } ], language: "english").call

      assert_includes reply, "• Matte Lipstick: £34.00"
      assert_includes reply, "I couldn't read the price on the amazon.co.uk link. Please send a screenshot that shows the price."
    end

    test "the big UK shops on .com addresses, which refuse to be read, get the screenshot request" do
      reply = PriceReply.new(prices: [ { "link" => "https://www.johnlewis.com/scarf/p1", "found" => false } ], language: "english").call

      assert_equal "I couldn't read the price on the johnlewis.com link. Please send a screenshot that shows the price.", reply
    end

    test "an unread link from a site not known to be in the UK is left to the AI" do
      assert_nil PriceReply.new(prices: [ { "link" => "https://shop.example.com/shoes", "found" => false } ], language: "english").call
    end

    test "a price in another currency gets the UK-only answer and no price" do
      reply = PriceReply.new(prices: [ { "link" => "https://shop.example.com/x", "found" => true, "name" => "Sneakers", "amount" => "99.00", "currency" => "USD" } ], language: "english").call

      assert_equal "The shop.example.com link shows the price in USD. We only order from UK websites, so please send the UK link for this item.", reply
    end

    test "speaks Roman Urdu and Urdu" do
      assert_includes PriceReply.new(prices: [ LIPSTICK ], language: "roman_urdu").call, "Website par prices yeh hain:"
      assert_includes PriceReply.new(prices: [ LIPSTICK ], language: "urdu").call, "ویب سائٹ پر قیمتیں یہ ہیں:"
      assert_includes PriceReply.new(prices: [ LIPSTICK ], language: "other").call, "Here are the prices on the website:"
    end

    test "adds the rupee estimate once the formula gives one" do
      reply = Quote.stub(:estimate_pkr, ->(amount) { amount * 400 }) do
        PriceReply.new(prices: [ LIPSTICK ], language: "english").call
      end

      assert_includes reply, "• Matte Lipstick: £34.00 (£28.33 + £5.67 UK VAT), about Rs 13,600 in Pakistan"
      assert_includes reply, "Our team will confirm the final price."
    end

    test "nothing to say without links" do
      assert_nil PriceReply.new(prices: [], language: "english").call
    end
  end
end
