require "test_helper"

module Ai
  class DescribedItemsTest < ActiveSupport::TestCase
    teardown { TestDescribedItems::AI_ANSWERS.clear }

    test "keeps the items in the customer's words and drops made-up ones" do
      TestDescribedItems::AI_ANSWERS << { "items" => [ { "name" => "Velvet foundation", "size" => "22N", "quantity" => 3 }, { "name" => "Handbag", "size" => nil, "quantity" => nil } ] }

      assert_equal [ { "name" => "Velvet foundation", "size" => "22N", "quantity" => 3 } ], DescribedItems.new.call("I need 3 Velvet foundations in 22N")
    end

    test "a few words aren't read, and no answer is no item" do
      TestDescribedItems::AI_ANSWERS << { "items" => [ { "name" => "order" } ] }

      assert_empty DescribedItems.new.call("order please")
      TestDescribedItems::AI_ANSWERS.clear
      assert_empty DescribedItems.new.call("I need 3 Velvet foundations")
    end
  end
end
