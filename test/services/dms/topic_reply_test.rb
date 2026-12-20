require "test_helper"

module Dms
  class TopicReplyTest < ActiveSupport::TestCase
    test "spots a request for pictures, but not a photo of their own" do
      [ "can you send more pictures of this?", "real pics please", "pics?", "iski tasveer bhej dein", "I want images" ].each do |text|
        assert TopicReply.pictures_asked?(text), text
      end
      [ "I will send you a photo of the price", "here is a photo", "price of this photo?", "how much is the item in this picture" ].each do |text|
        assert_not TopicReply.pictures_asked?(text), text
      end
    end

    test "spots anger at the bot" do
      [ "Still the same bullshit answer", "you're useless", "wtf", "bakwas band karo" ].each { |text| assert TopicReply.frustrated?(text), text }
      [ "thanks for the help", "is it the same colour?" ].each { |text| assert_not TopicReply.frustrated?(text), text }
    end

    test "a picture request with no item yet gets the browsing reply, with no handoff" do
      reply = TopicReply.new.call(topic: "pictures", language: "roman_urdu", has_item: false)

      assert_equal TopicReply::REPLIES["browsing"]["roman_urdu"], reply["reply_text"]
      assert_equal "browsing", reply["facts"]["topic"]
    end
  end
end
