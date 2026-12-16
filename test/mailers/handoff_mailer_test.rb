require "test_helper"

class HandoffMailerTest < ActionMailer::TestCase
  test "buyer handoff lists every item, the address and the chat summary" do
    conversation = create_conversation!
    summary = {
      "customer" => { "display_name" => "Customer", "ig_scoped_user_id" => conversation.instagram_contact.ig_scoped_user_id },
      "conversation" => { "id" => conversation.id },
      "items" => [
        { "number" => 2, "name" => "Leather Tote", "status" => "wants", "source" => "screenshot", "order_type" => "custom", "price" => "£45.00", "vat" => "£7.50" },
        { "number" => 1, "name" => "Matte Lipstick", "status" => "asked", "source" => "link", "order_type" => "custom", "url" => "https://shop.example.co.uk/lipstick" }
      ],
      "chat_summary" => "Asked about delivery to Karachi.",
      "handoff_reason" => "Interested buyer with required contact details collected for human follow-up.",
      "latest_customer_message" => "House 1, Street 2",
      "collected_info" => { "phone" => "+923000000000", "city" => "Karachi", "address" => "House 1, Street 2" },
      "missing_info" => [],
      "recent_messages" => []
    }

    mail = HandoffMailer.with(conversation: conversation, summary: summary, recipient: "handoff@example.com").buyer_handoff
    text = mail.text_part.body.decoded
    html = mail.html_part.body.decoded

    assert_includes text, "- #2 Leather Tote [wants] £45.00 (incl. £7.50 UK VAT)"
    assert_includes text, "Link: https://shop.example.co.uk/lipstick"
    assert_includes text, "- Address: House 1, Street 2"
    assert_includes text, "Asked about delivery to Karachi."
    assert_includes html, "#2 Leather Tote"
    assert_includes html, "Open product link"
    assert_includes html, "House 1, Street 2"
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
