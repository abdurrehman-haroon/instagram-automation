require "test_helper"

module Instagram
  class PostCaptionTest < ActiveSupport::TestCase
    test "a caption with two items gives one product each, with colour, size and price" do
      caption = "Zara Knit Polo Sweater\nColor Burgundy\nSize S\nPrice Rs8,500\n\nZara Soft Touch Top\nColor Light Grey\nSize S\nPrice Rs3,800\n#zara"

      first, second = PostCaption.products(caption)

      assert_equal [ "Zara Knit Polo Sweater", "Burgundy, S", BigDecimal("8500"), "PKR" ], [ first.name, first.variant, first.amount, first.currency ]
      assert_equal [ "Zara Soft Touch Top", "Light Grey, S", BigDecimal("3800") ], [ second.name, second.variant, second.amount ]
    end

    test "details may use a colon or a dash, and an intro line is not the name" do
      caption = "New in this week!\nZARA - Ribbed knit sweater\nColour: black\nSize - M\nPrice: Rs 8,700"

      product = PostCaption.products(caption).sole

      assert_equal [ "ZARA - Ribbed knit sweater", "black, M", BigDecimal("8700") ], [ product.name, product.variant, product.amount ]
    end

    test "items without a price, and captions with none, give nothing" do
      assert_empty PostCaption.products("The doors are open\n#shop")
      assert_empty PostCaption.products("Linen shirt\nSize M\nPrice on request")
      assert_empty PostCaption.products(nil)
    end
  end
end
