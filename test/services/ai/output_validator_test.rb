require "test_helper"

module Ai
  class OutputValidatorTest < ActiveSupport::TestCase
    test "a refusal given as a list is read, and unknown values are dropped" do
      assert_equal "phone", facts("refused" => [ "phone" ])["refused"]
      assert_equal "address", facts("refused" => "address")["refused"]
      assert_equal "none", facts("refused" => [ "email" ])["refused"]
    end

    test "item numbers are whole numbers only" do
      assert_equal [ 1, 3 ], facts("wants_items" => [ 1, "3", "two", 0, 1 ])["wants_items"]
    end

    private

    def facts(fields)
      OutputValidator.call({ "reply_text" => "Sure!" }.merge(fields).to_json)["facts"]
    end
  end
end
