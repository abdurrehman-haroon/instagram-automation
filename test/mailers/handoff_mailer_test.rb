require "test_helper"

class HandoffMailerTest < ActionMailer::TestCase
  test "buyer handoff includes product reference route and link" do
    conversation = create_conversation!
    summary = {
      "customer" => {
        "display_name" => "Customer",
        "ig_scoped_user_id" => conversation.instagram_contact.ig_scoped_user_id
      },
      "conversation" => { "id" => conversation.id },
      "product" => "https://instagram.com/stories/faradini/123",
      "product_reference" => {
        "type" => "instagram_reference",
        "source" => "instagram",
        "route" => "story_reply",
        "route_label" => "Instagram Story Reply",
        "content_type" => "story",
        "media_id" => "story-123",
        "asset_url" => "https://instagram.com/stories/faradini/123",
        "title" => "Story product",
        "primary_text" => "Story product",
        "secondary_text" => "Story - Media ID story-123",
        "action_label" => "Open story asset",
        "preview_url" => "https://instagram.com/stories/faradini/123",
        "source_attachment_types" => [ "story" ]
      },
      "handoff_reason" => "Interested buyer with required contact details collected for human follow-up.",
      "latest_customer_message" => "i want this",
      "website_prices" => [ "Matte Lipstick: £34.00 (https://shop.example.co.uk/lipstick)" ],
      "collected_info" => {},
      "missing_info" => [],
      "recent_messages" => []
    }

    mail = HandoffMailer.with(
      conversation: conversation,
      summary: summary,
      recipient: "handoff@example.com"
    ).buyer_handoff
    body = mail.body.encoded

    assert_includes body, "Instagram Story Reply"
    assert_includes body, "Story product"
    assert_includes body, "Open story asset"
    assert_includes body, "https://instagram.com/stories/faradini/123"
    assert_includes body, "story-123"
    assert_includes mail.text_part.body.decoded, "Website price: Matte Lipstick: £34.00 (https://shop.example.co.uk/lipstick)"
    assert_includes mail.html_part.body.decoded, "Website price: Matte Lipstick: £34.00"
  end

  private

  def create_conversation!
    contact = InstagramContact.create!(ig_scoped_user_id: "handoff-mailer-user")
    status = InstagramConversation.status_by_slug!("active")
    InstagramConversation.create!(
      instagram_contact: contact,
      status: status,
      disposition: status.dispositions.active.find_by(slug: "general")
    )
  end
end
