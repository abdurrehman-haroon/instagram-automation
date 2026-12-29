require "test_helper"

module Instagram
  class SharedMediaTest < ActiveSupport::TestCase
    FILE = "https://example.com/file".freeze
    REEL = "https://www.instagram.com/reel/AbC-123_x/".freeze

    # Every kind of message Instagram documents: its label, whether a copy is kept, and whether it is linked.
    KINDS = {
      "post" => [ { "type" => "ig_post", "payload" => { "url" => FILE } }, "Post", true, true ],
      "older post share" => [ { "type" => "share", "payload" => { "url" => FILE } }, "Post", true, true ],
      "media" => [ { "type" => "media", "payload" => { "url" => FILE } }, "Post", true, true ],
      "post sent as a link" => [ { "type" => "share", "payload" => { "url" => "https://www.instagram.com/p/AbC/" } }, "Post", false, false ],
      "reel" => [ { "type" => "ig_reel", "payload" => { "url" => REEL } }, "Reel", false, false ],
      "reel sent as a file" => [ { "type" => "reel", "payload" => { "url" => FILE } }, "Reel", true, true ],
      "video" => [ { "type" => "video", "payload" => { "url" => FILE } }, "Video", true, true ],
      "GIF" => [ { "type" => "animated_image", "payload" => { "url" => FILE } }, "GIF", true, true ],
      "file" => [ { "type" => "file", "payload" => { "url" => FILE } }, "File", true, true ],
      "story mention" => [ { "type" => "story_mention", "payload" => { "url" => FILE } }, "Mentioned you in their story", false, true ],
      "forwarded story" => [ { "type" => "ig_story", "payload" => { "url" => FILE } }, "Story", false, true ],
      "disappearing photo" => [ { "type" => "ephemeral" }, "Disappearing photo or video. Instagram only shows it in its own app.", false, false ],
      "photo" => [ { "type" => "image", "payload" => { "url" => FILE } }, nil, false, false ],
      "voice note" => [ { "type" => "audio", "payload" => { "url" => FILE } }, nil, false, false ],
      "contact card" => [ { "type" => "template", "payload" => {} }, nil, false, false ]
    }.freeze

    test "each kind of attachment is labelled, and copied only when we may keep it" do
      KINDS.each do |kind, (attachment, label, copied, linked)|
        shared = SharedMedia.new("attachments" => [ attachment ])

        label.nil? ? assert_nil(shared.label, kind) : assert_equal(label, shared.label, kind)
        assert_equal (copied ? [ FILE ] : []), shared.file_urls, kind
        assert_equal (linked ? [ FILE ] : []), shared.temporary_urls, kind
      end
    end

    test "our story is copied when a customer replies to it, but theirs is not when the team replies" do
      reply = { "reply_to" => { "story" => { "id" => "1", "url" => FILE } } }

      assert_equal [ FILE ], SharedMedia.new(reply).file_urls
      assert_empty SharedMedia.new(reply.merge("is_echo" => true)).file_urls
      assert_equal [ FILE ], SharedMedia.new(reply.merge("is_echo" => true)).temporary_urls
    end

    test "an ad's photo, two videos in one message, and a plain text" do
      ad = { "text" => "hi", "referral" => { "source" => "ADS", "ads_context_data" => { "photo_url" => FILE } } }
      videos = { "attachments" => [ { "type" => "video", "payload" => { "url" => FILE } }, { "type" => "video", "payload" => { "url" => "#{FILE}-2" } } ] }

      assert_equal [ "Came from an ad", [ FILE ] ], [ SharedMedia.new(ad).label, SharedMedia.new(ad).file_urls ]
      assert_equal [ FILE, "#{FILE}-2" ], SharedMedia.new(videos).file_urls
      assert_not SharedMedia.new("text" => "hi", "reply_to" => { "mid" => "m1" }).any?
      assert_not SharedMedia.new(nil).any?
    end

    test "only a real Instagram page gets the player, and unsafe links are ignored" do
      assert_equal "https://www.instagram.com/reel/AbC-123_x/embed/", shared_post(REEL).embed_url
      assert_nil shared_post("https://instagram.com.example.com/reel/AbC/").embed_url
      assert_empty shared_post("javascript:alert(1)").temporary_urls
    end

    private

    def shared_post(url)
      SharedMedia.new("attachments" => [ { "type" => "ig_reel", "payload" => { "url" => url } } ])
    end
  end
end
