require "test_helper"

module Workflow
  class ReplyGuardrailsTest < ActiveSupport::TestCase
    PRICE = ReplyGuardrails::PRICE_REPLACEMENTS["english"]
    TIMING = ReplyGuardrails::TIMING_REPLACEMENT

    test "replaces delivery times the business never gave" do
      [
        "Delivery typically takes 3–5 business days, though exact timing can vary.",
        "It usually takes a few days after the order is confirmed.",
        "You will get it within two to three weeks.",
        "We offer next-day delivery.",
        "Delivery 2 se 3 din mein ho jati hai."
      ].each do |claim|
        assert_equal "Yes, we deliver to Lahore. #{TIMING} Could you share your phone number?",
          guard("Yes, we deliver to Lahore. #{claim} Could you share your phone number?"), claim
      end
    end

    test "says the replacement only once" do
      assert_equal TIMING, guard("It takes 3 days. Sometimes it takes 2 weeks.")
    end

    test "keeps times written in the business notes" do
      reply = "Delivery takes 3–5 business days."

      assert_equal reply, guard(reply, approved_text: "Delivery takes 3 to 5 working days.")
      assert_equal TIMING, guard(reply, approved_text: "Delivery takes 10 days.")
    end

    test "keeps a price the business wrote, and replaces any other" do
      reply = "The price is Rs 8,700 for size M."

      assert_equal reply, guard(reply, approved_text: "ZARA - Ribbed knit sweater | Size: M | Price: Rs 8,700")
      assert_equal "#{PRICE}", guard(reply, approved_text: "Price: Rs 9,500")
    end

    test "replaces a made-up price however it is worded" do
      assert_equal "#{PRICE} Would you like to order it?",
        guard("The ribbed knit sweater is priced at Rs 4,200. Would you like to order it?")
      assert_equal "#{PRICE}", guard("It costs Rs 4,200.")
      assert_equal "It costs Rs 8,700.", guard("It costs Rs 8,700.", approved_text: "Price: Rs 8,700")
    end

    test "replaces every amount the business never wrote, whatever words are around it" do
      [
        "Sure! The price for the Brightening Moisturizer (UK link) is Rs 6,200.", "Sure! It will be around Rs. 6,200.", "Sure! That's £38.00 on the website.",
        "Sure! You can have it for 6200 rupees.", "Sure! Total: PKR 6,200 with delivery, a good price.", "Sure! It's 38 pounds."
      ].each { |reply| assert_equal "Sure! #{PRICE} Shall we go on?", guard("#{reply} Shall we go on?"), reply }

      assert_equal "Hamari team final price confirm kar ke aap ko bhej degi.", guard("Yeh Rs 6,200 ka hai.", language: "roman_urdu")
    end

    test "keeps amounts that aren't a price, and those the business wrote" do
      [ "The advance on a Rs 25,000 order is 60%, so Rs 15,000.", "Noted, your budget is Rs 5,000.", "I noted 2 of them in size 38." ].each { |reply| assert_equal reply, guard(reply) }
      assert_equal "It's Rs. 8,700.".sub("Rs. ", "Rs "), guard("It's Rs. 8,700.", approved_text: "Rs 8,700")
    end

    test "replaces a whole sentence with an unsafe claim, once" do
      assert_equal "Yes! Our team can share the sourcing details. Which item do you like?",
        guard("Yes! All our items are 100% authentic from the UK. Which item do you like?")
      assert_equal "Our team will confirm if it is available.", guard("It is available in black. This is in stock too.")
    end

    test "keeps authenticity the business claims, without a guarantee" do
      assert_equal "Yes! All our items are authentic from the UK.",
        guard("Yes! All our items are 100% authentic from the UK.", approved_text: "Items are bought from official UK websites, so items are authentic.")
    end

    test "leaves ordinary replies alone" do
      [
        "Have a nice day! Which item do you like?",
        "Please share the link: https://example.co.uk/p/shelf-5-days",
        "Our team will follow up with you."
      ].each { |reply| assert_equal reply, guard(reply) }
    end

    test "a reply with two questions ends after the first" do
      assert_equal "It is black. Would you like to order it?", guard("It is black. Would you like to order it? What is your number?")
    end

    test "drops whole sentences from a long reply" do
      answer = "Quotes are based on the item price, weight, air shipping, customs duty and distribution costs, " \
        "and delivery charges to your local station are added on top of that. "
      follow_up = "If you have a specific item in mind, please share the product link for a custom order, " \
        "or the exact Instagram post, story or highlight so the team can review it."
      reply = "#{answer}#{follow_up}"

      assert_operator reply.length, :>, ReplyGuardrails::MAX_LENGTH
      assert_equal answer.strip, guard(reply)
    end

    test "shortens a single long sentence at a word" do
      reply = "word " * 100

      guarded = guard(reply)

      assert_operator guarded.length, :<=, ReplyGuardrails::MAX_LENGTH
      assert guarded.end_with?("word...")
    end

    test "replaces a way to pay the business never wrote about" do
      cod = "Yes, you can pay cash on delivery. Would you like to order it?"

      assert_equal "Our team will confirm the payment options. Would you like to order it?", guard(cod)
      assert_equal cod, guard(cod, approved_text: "On orders under Rs 10,000 the rest can be paid cash on delivery.")
      assert_equal "Our team will confirm the payment options.", guard("JazzCash bhi chalta hai.", approved_text: "Pay by bank transfer.")
    end

    test "never says a post shows a price when it gives none" do
      reply = "You can see the price in our post. Would you like to order it?"

      assert_equal "Our team will send you the price. Would you like to order it?", guard(reply, post_price: false)
      assert_equal reply, guard(reply)
    end

    test "leaves out saved details the customer hasn't confirmed" do
      withheld = { "city" => "Lahore", "address" => "House 1, Street 2", "phone" => "+923000000000" }

      assert_equal "Delivery takes 3-5 days.", guard("Delivery to Lahore takes 3-5 days.", approved_text: "3-5 days", withheld: withheld)
      assert_equal "Delivery 3-5 din lagte hain.", guard("Delivery Lahore tak 3-5 din lagte hain.", approved_text: "3-5 din", withheld: withheld)
      assert_equal "Thanks!", guard("Thanks! We'll send it to House 1, Street 2.", withheld: withheld)
      assert_equal "Our team will confirm your delivery details.", guard("We'll call +923000000000.", withheld: withheld)
    end

    test "replaces made-up stock, but not things done" do
      [
        "Our best‑selling items are denim jackets.", "We have a range of stylish wallets.", "We don’t have wool gloves in stock.",
        "We do have grey wool scarves."
      ].each do |claim|
        assert_equal "#{ReplyGuardrails::STOCK_REPLACEMENT} Would you like one?", guard("#{claim} Would you like one?"), claim
      end
      assert_equal "We have delivered over 1,500 orders.", guard("We have delivered over 1,500 orders.")
      assert_equal "Thanks, we have noted your address.", guard("Thanks, we have noted your address.")
    end

    test "replaces a promise to send pictures, but not asking them for a photo" do
      assert_equal "#{ReplyGuardrails::PICTURE_REPLACEMENT} Let me know!", guard("Sure, I’ll share some wallet images with you right away. Let me know!")
      assert_equal "Please send a photo that shows the price.", guard("Please send a photo that shows the price.")
    end

    private

    def guard(text, approved_text: "", post_price: true, withheld: {}, language: nil)
      ReplyGuardrails.new(reply_text: text, approved_text: approved_text, post_price: post_price, withheld: withheld, language: language).call
    end
  end
end
