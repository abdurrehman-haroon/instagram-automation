require "test_helper"

class QuickReplyBuilderTest < ActiveSupport::TestCase
  test "builds the pakistan city quick replies with other at the end" do
    replies = Instagram::Delivery::QuickReplyBuilder.new.city_collection

    assert_equal 12, replies.size
    assert_equal "Karachi", replies.first["title"]
    assert_equal "Other", replies.last["title"]
    assert_equal "CITY:Other", replies.last["payload"]
  end
end
