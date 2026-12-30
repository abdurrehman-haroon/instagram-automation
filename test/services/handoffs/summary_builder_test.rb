require "test_helper"

module Handoffs
  class SummaryBuilderTest < ActiveSupport::TestCase
    test "lists every item of the lead, wanted first, with the customer's details and the chat summary" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923000000000")
      conversation.instagram_contact.save_from_team(city: "Karachi")
      conversation.update!(summary: "Asked about delivery.")
      lead = conversation.open_lead!
      add = ->(**attrs) { lead.customer_items.create!(instagram_contact: conversation.instagram_contact, instagram_conversation: conversation, number: lead.next_item_number, **attrs) }
      add.call(source: "link", order_type: "custom", name: "Matte Lipstick", url: "https://shop.example.co.uk/lipstick", price: 34, currency: "GBP")
      add.call(source: "screenshot", order_type: "custom", name: "Leather Tote", price: 45, currency: "GBP", status: "wants", description: "A brown tote")

      lead.customer_items.first.tap { |item| item.details_from = "team" }.update!(price: 35)

      summary = SummaryBuilder.new(conversation: conversation).call

      tote, lipstick = summary.fetch("items")
      assert_equal({ "number" => 2, "name" => "Leather Tote", "status" => "wants", "source" => "screenshot", "order_type" => "custom",
        "price" => "£45.00", "vat" => "£7.50", "quantity" => 1, "needs_link" => true, "description" => "A brown tote" }, tote)
      assert_equal [ "Matte Lipstick", "https://shop.example.co.uk/lipstick" ], lipstick.values_at("name", "url")
      assert_equal({ "phone" => "+923000000000", "city" => "Karachi" }, summary.fetch("collected_info"))
      assert_equal [ "city" ], summary.fetch("added_by_team")
      assert_equal [ "price" ], lipstick.fetch("from_team")
      assert_equal [ "address" ], summary.fetch("missing_info")
      assert_equal "Asked about delivery.", summary.fetch("chat_summary")
    end

    test "recent messages are newest first in buyer handoff summary" do
      conversation = create_conversation!
      old_message = create_message!(
        conversation: conversation,
        content: "old handoff message",
        received_at: 2.hours.ago
      )
      new_message = create_message!(
        conversation: conversation,
        content: "new handoff message",
        received_at: 1.hour.ago
      )

      summary = SummaryBuilder.new(conversation: conversation).call

      assert_equal [ new_message.summary, old_message.summary ], summary.fetch("recent_messages").map { |message| message.fetch("summary") }
    end

    private

    def create_conversation!
      contact = InstagramContact.create!(ig_scoped_user_id: "handoff-summary-user")
      status = InstagramConversation.status_by_slug!("active")
      InstagramConversation.create!(
        instagram_contact: contact,
        status: status,
        disposition: status.dispositions.active.find_by(slug: "general")
      )
    end

    def create_message!(conversation:, content:, received_at:)
      InstagramMessage.create!(
        instagram_contact: conversation.instagram_contact,
        instagram_conversation: conversation,
        direction: "inbound",
        role: "customer",
        platform_message_id: "mid-#{SecureRandom.hex(4)}",
        content: content,
        status: InstagramMessage.status_by_slug!("message_received"),
        received_at: received_at
      )
    end
  end
end
