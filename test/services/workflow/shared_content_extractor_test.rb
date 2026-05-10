require "test_helper"

module Workflow
  module Contacts
    class SharedContentExtractorTest < ActiveSupport::TestCase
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
      end
    end
  end
end
