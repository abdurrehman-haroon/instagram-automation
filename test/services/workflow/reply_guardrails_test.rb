require "test_helper"

module Workflow
  class ReplyGuardrailsTest < ActiveSupport::TestCase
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

    test "leaves ordinary replies alone" do
      [
        "Have a nice day! Which item do you like?",
        "Please share the link: https://example.co.uk/p/shelf-5-days",
        "Our team will follow up with you."
      ].each { |reply| assert_equal reply, guard(reply) }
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

    private

    def guard(text, approved_text: "")
      ReplyGuardrails.new(reply_text: text, approved_text: approved_text).call
    end
  end
end
