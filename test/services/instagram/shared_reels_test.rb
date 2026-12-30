require "test_helper"

module Instagram
  class SharedReelsTest < ActiveSupport::TestCase
    LINK = "https://www.instagram.com/reel/AbC-123_x/".freeze

    setup do
      Rails.cache.clear
      TestOwnMedia::MEDIA.replace([ { "id" => "own-1", "permalink" => LINK } ])
    end

    teardown do
      TestOwnMedia::MEDIA.clear
      Rails.cache.clear
    end

    test "a reel of ours becomes a post of ours, also with extras in its link" do
      assert_equal [ "post", "own-1", "Red bag" ], reel("#{LINK}?igsh=abc").values_at("content_type", "media_id", "title")
    end

    test "another page's reel stays a reel, and one we can't check is unknown" do
      other = "https://www.instagram.com/reel/Other1/"
      assert_equal %w[reel other], reel(other).values_at("content_type", "owner")

      Rails.cache.clear
      TestOwnMedia::MEDIA.replace([ MetaGraph::Error.new("down") ])
      assert_equal %w[reel unknown], reel(other).values_at("content_type", "owner")
    end

    test "with more posts than we read, a reel not found may still be an older one of ours" do
      TestOwnMedia::MEDIA.replace(Array.new(500) { |n| { "id" => n.to_s, "permalink" => "https://www.instagram.com/p/code#{n}/" } })

      assert_equal "unknown", reel("https://www.instagram.com/reel/Older1/")["owner"]
    end

    test "Instagram isn't asked when no reel was shared" do
      TestOwnMedia::MEDIA.replace([ RuntimeError.new("asked") ])
      post = { "content_type" => "post", "media_id" => "1" }

      assert_equal [ post ], SharedReels.new(account: connected_account).call([ post ])
    end

    private

    def reel(url)
      SharedReels.new(account: connected_account).call([ { "content_type" => "reel", "media_id" => "video-1", "title" => "Red bag", "asset_url" => url } ]).sole
    end
  end
end
