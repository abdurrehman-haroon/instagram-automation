require "test_helper"

class CustomerItemTest < ActiveSupport::TestCase
  test "a UK price carries its VAT, a rupee price none" do
    conversation = create_conversation!
    lead = conversation.open_lead!
    uk = lead.customer_items.create!(instagram_contact: conversation.instagram_contact, instagram_conversation: conversation,
      number: 1, source: "screenshot", order_type: "custom", name: "Wool Scarf", price: 55, currency: "GBP")
    ours = lead.customer_items.create!(instagram_contact: conversation.instagram_contact, instagram_conversation: conversation,
      number: 2, source: "our_post", order_type: "in_stock", media_id: "post-1", price: 8500, currency: "PKR")

    assert_equal BigDecimal("9.17"), uk.vat
    assert_equal "£55.00", uk.price_text
    assert_nil ours.vat
    assert_equal "Rs 8,500", ours.price_text
    assert_equal "our post post-1", ours.label
  end

  test "the same link is one item per lead" do
    conversation = create_conversation!
    lead = conversation.open_lead!
    attrs = { instagram_contact: conversation.instagram_contact, instagram_conversation: conversation, source: "link", url: "https://www.example.co.uk/item" }
    lead.customer_items.create!(number: 1, **attrs)

    assert_raises(ActiveRecord::RecordNotUnique) { lead.customer_items.create!(number: 2, **attrs) }
  end
end
