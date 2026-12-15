require "test_helper"

module Dms
  class OtherPageRedirectTest < ActiveSupport::TestCase
    Message = Struct.new(:customer_text)
    Batch = Struct.new(:messages, :shared_content)

    setup { DmSetting.current.update!(other_page_username: "@home.example", other_page_topics: [ "sofa", "dining table", "trolley" ]) }

    test "matches whole topic words in the text or in the title of the post or ad" do
      assert redirect("Is the dining table available?").matches?
      assert redirect("price", titles: [ "Meet our serving trolley" ]).matches?
      assert redirect("Do you have sofas?").matches?
      assert_not redirect("I want sofasets").matches?
      assert_not redirect("price", titles: [ "Zara city bag" ]).matches?
    end

    test "is off without a username" do
      DmSetting.current.update!(other_page_username: " ")

      assert_not redirect("sofa price").matches?
    end

    test "replies in the customer's language with the page link" do
      assert_includes redirect("sofa price").call["reply_text"], "https://www.instagram.com/home.example/"
      assert_equal "roman_urdu", redirect("sofa kitne ka hai").call.dig("facts", "language")
      assert_equal "urdu", redirect("یہ sofa کتنے کا ہے").call.dig("facts", "language")
      assert_equal "english", redirect("sofa kitne ka hai").call(language: "english").dig("facts", "language")
    end

    private

    def redirect(text, titles: [])
      batch = Batch.new([ Message.new(text) ], titles.map { |title| { "content_type" => "ad", "title" => title } })
      OtherPageRedirect.new(batch: batch, state: {})
    end
  end
end
