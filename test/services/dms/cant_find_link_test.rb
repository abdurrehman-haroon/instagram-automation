require "test_helper"

module Dms
  class CantFindLinkTest < ActiveSupport::TestCase
    FAQS = [ { "title" => "Shop", "answer" => "We are at 20-C, AB1 2CD Road" }, { "title" => "Amazon", "answer" => "Try Amazon UK with the postcode SW1A 1AA." } ].freeze

    setup { @conversation = create_conversation! }

    test "sends them to Amazon UK with the postcode from the FAQ, in their language" do
      assert_equal "No problem! Please look for it on Amazon UK: https://www.amazon.co.uk and send us the product link. " \
        "When it asks for a delivery location, enter this postcode (postal code): SW1A 1AA", answer("I can’t find a UK link for it").reply_text("english")
      assert_includes answer("link nahi mil raha").reply_text("roman_urdu"), "postcode (postal code) daal dein: SW1A 1AA"
      assert_not_includes answer("no link", faqs: []).reply_text("english"), "postcode"
    end

    test "when it isn't on Amazon either, the team looks for it" do
      assert_includes answer("Can’t find this on amazon").reply_text("english"), "our team will look for it"

      create_dm!(@conversation, :assistant, answer("no link").reply_text("english"))
      still_missing = answer("can't find it")
      assert still_missing.matches?
      assert_includes still_missing.reply_text("english"), "our team will look for it"
    end

    test "only a missing link counts" do
      [ "I can't find the link", "couldn't find it on any website", "I don't have the link", "link nahi hai", "UK website pe nahi mil raha", "لنک نہیں مل رہا" ].each do |text|
        assert answer(text).matches?, text
      end
      [ "I can't find it", "mera order nahi mila", "I didn't get my order link", "can't find your shop online", "here is the link", "do you have a link?", "nahi", "amazon" ].each do |text|
        assert_not answer(text).matches?, text
      end

      create_dm!(@conversation, :assistant, "Could you send the UK link?")
      assert answer("I can't find it").matches?
      assert_not answer("I can't find it", external_product_links: [ "https://www.example.co.uk/a" ]).matches?
    end

    private

    def answer(text, faqs: FAQS, **shared)
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(messages: [ InstagramMessage.new(content: text, payload: {}) ],
        shared_content: [], external_product_links: [], image_urls: [], **shared)
      CantFindLink.new(batch: batch, conversation: @conversation.reload, faqs: faqs)
    end
  end
end
