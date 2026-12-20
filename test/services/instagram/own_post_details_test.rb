require "test_helper"

module Instagram
  class OwnPostDetailsTest < ActiveSupport::TestCase
    CAPTION = "ZARA - Ribbed knit sweater\nColor: black\nSize: M\nPrice: Rs 8,700\n#zara #winter".freeze

    teardown { TestPostCaptions::CAPTIONS.clear }

    test "gives the item, size, colour and price from our post's caption" do
      TestPostCaptions::CAPTIONS["m1"] = CAPTION

      assert_equal [ "ZARA - Ribbed knit sweater | Color: black | Size: M | Price: Rs 8,700" ], details([ post("m1") ])
    end

    test "gives one line per item when a post shows several" do
      TestPostCaptions::CAPTIONS["m2"] = "Zara Knit Polo Sweater\nColor Burgundy\nSize S\nPrice Rs8,500\n\n" \
        "Zara Soft Touch Top\nColor Light Grey\nSize S\nPrice Rs3,800"

      assert_equal [ "Zara Knit Polo Sweater | Color Burgundy | Size S | Price Rs8,500",
        "Zara Soft Touch Top | Color Light Grey | Size S | Price Rs3,800" ], details([ post("m2") ])
    end

    test "skips captions without a price, posts Instagram will not show us, stories and ads" do
      TestPostCaptions::CAPTIONS["no-price"] = "The doors are open\n#shop"
      TestPostCaptions::CAPTIONS["not-ours"] = MetaGraph::Error.new("Unsupported get request")

      items = [ post("no-price"), post("not-ours"), { "content_type" => "story", "media_id" => "s1" }, { "content_type" => "ad", "media_id" => "a1" } ]
      assert_empty details(items)
    end

    test "asks Instagram nothing without a token" do
      TestPostCaptions::CAPTIONS["m1"] = CAPTION
      account = connected_account
      account.update_columns(access_token: nil)

      assert_empty OwnPostDetails.new(account: account).call([ post("m1") ])
    end

    private

    def details(items)
      OwnPostDetails.new(account: connected_account).call(items)
    end

    def post(media_id)
      { "content_type" => "post", "media_id" => media_id, "title" => "Shared post" }
    end
  end
end
