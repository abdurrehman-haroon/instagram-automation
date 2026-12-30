require "test_helper"

module Workflow
  module Contacts
    class SharedContentExtractorTest < ActiveSupport::TestCase
      test "a reel comes with its caption, link and ID" do
        item = SharedContentExtractor.new.call(message_payload: { "attachments" => [ { "type" => "ig_reel",
          "payload" => { "reel_video_id" => "123", "title" => "New arrivals", "url" => "https://www.instagram.com/reel/AbC/" } } ] }).sole

        assert_equal [ "reel", "123", "New arrivals", "https://www.instagram.com/reel/AbC/" ], item.values_at("content_type", "media_id", "title", "asset_url")
      end

      test "extracts instagram template attachment references" do
        items = SharedContentExtractor.new.call(
          message_payload: {
            "attachments" => [
              {
                "type" => "template",
                "payload" => {
                  "title" => "Blue dress post",
                  "url" => "https://www.instagram.com/p/abc123/",
                  "ig_post_media_id" => "media-123"
                }
              }
            ]
          }
        )

        assert_equal 1, items.length
        assert_equal "media-123", items.first.fetch("media_id")
        assert_equal "Blue dress post", items.first.fetch("title")
        assert_equal "https://www.instagram.com/p/abc123/", items.first.fetch("asset_url")
        assert_includes items.first.fetch("source_attachment_types"), "template"
      end

      test "a contact card, which a typed phone number becomes, is not a shared post" do
        items = SharedContentExtractor.new.call(
          message_payload: { "attachments" => [ { "type" => "template", "payload" => { "generic" => { "elements" => [ {} ] } } } ] }
        )

        assert_empty items
      end

      test "a message that starts from an ad carries the ad's title" do
        items = SharedContentExtractor.new.call(
          message_payload: {
            "text" => "price?",
            "referral" => { "source" => "ADS", "type" => "OPEN_THREAD", "ad_id" => "ad-1", "ads_context_data" => { "ad_title" => "Serving trolley" } }
          }
        )

        assert_equal [ { "content_type" => "ad", "media_id" => "ad-1", "title" => "Serving trolley", "source_attachment_types" => [ "ad" ] } ], items
      end

      test "extracts instagram post attachment references" do
        post_url = "https://lookaside.fbsbx.com/ig_messaging_cdn/?asset_id=18100000000000002&signature=abc"

        items = SharedContentExtractor.new.call(
          message_payload: {
            "attachments" => [
              {
                "type" => "ig_post",
                "payload" => {
                  "url" => post_url,
                  "title" => "this is a test post",
                  "ig_post_media_id" => "18100000000000002"
                }
              }
            ]
          }
        )

        assert_equal 1, items.length
        assert_equal "post", items.first.fetch("content_type")
        assert_equal "18100000000000002", items.first.fetch("media_id")
        assert_equal "this is a test post", items.first.fetch("title")
        assert_equal post_url, items.first.fetch("asset_url")
        assert_includes items.first.fetch("source_attachment_types"), "ig_post"
      end

      test "extracts story and reply context" do
        items = SharedContentExtractor.new.call(
          message_payload: {
            "story" => { "id" => "story-1", "url" => "https://instagram.com/stories/example/1" },
            "reply_to" => { "mid" => "reply-mid-1" }
          }
        )

        assert_equal [ "reply", "story" ], items.map { |item| item.fetch("content_type") }.sort
        assert_includes items.map { |item| item["media_id"] }, "story-1"
        assert_includes items.map { |item| item["media_id"] }, "reply-mid-1"
        assert_includes items.map { |item| item["title"] }, "Instagram story reply reference"
      end

      test "extracts story from nested reply_to story payload" do
        story_url = "https://lookaside.fbsbx.com/ig_messaging_cdn/?asset_id=18100000000000001&signature=abc"

        items = SharedContentExtractor.new.call(
          message_payload: {
            "mid" => "mid-1",
            "text" => "i want this",
            "reply_to" => {
              "story" => {
                "id" => "18100000000000001",
                "url" => story_url
              }
            }
          }
        )

        story = items.find { |item| item["content_type"] == "story" }
        reply = items.find { |item| item["content_type"] == "reply" }

        assert story
        assert_equal "18100000000000001", story.fetch("media_id")
        assert_equal story_url, story.fetch("asset_url")
        assert_equal "Instagram story", story.fetch("title")
        assert_includes story.fetch("source_attachment_types"), "story"
        assert reply
        assert_equal "Instagram story reply reference", reply.fetch("title")
      end
    end
  end
end
