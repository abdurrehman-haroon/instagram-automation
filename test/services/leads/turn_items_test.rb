require "test_helper"

module Leads
  class TurnItemsTest < ActiveSupport::TestCase
    setup do
      @conversation = create_conversation!
    end

    test "links and shared posts are numbered before the AI is called, with one number spare" do
      message = create_dm!(@conversation, :customer, "how much?", payload: {
        "external_product_links" => [ "https://www.example.co.uk/scarf" ],
        "shared_content" => [ { "content_type" => "post", "media_id" => "post-1", "title" => "Red leather bag" }, { "content_type" => "reply", "media_id" => "m-1" } ]
      })
      prices = [ { "link" => "https://www.example.co.uk/scarf", "found" => true, "name" => "Wool Scarf", "amount" => "35.00", "currency" => "GBP" } ]
      items = turn_items(link_prices: prices)

      assert_equal [ "1. Wool Scarf (£35.00, custom order from a UK website, new in these messages)",
        "2. Red leather bag (in stock (our post), new in these messages)",
        "3. (for an item in a photo or described in these messages, if there is one)" ], items.prompt_lines

      lead = items.record!(facts: facts, phone_given: false)
      scarf, bag = lead.customer_items.to_a
      assert_equal [ "link", "custom", BigDecimal("35"), BigDecimal("5.83"), message ], [ scarf.source, scarf.order_type, scarf.price, scarf.vat, scarf.first_message ]
      assert_equal [ "our_post", "in_stock", "post-1" ], [ bag.source, bag.order_type, bag.media_id ]
      assert_equal "browsing", lead.stage
    end

    test "a shared post with two priced items gets a number for each, and both can be wanted" do
      caption = "Zara Knit Polo Sweater\nColor Burgundy\nSize S\nPrice Rs8,500\n\nZara Soft Touch Top\nColor Light Grey\nSize S\nPrice Rs3,800"
      create_dm!(@conversation, :customer, nil, payload: { "shared_content" => [ { "content_type" => "post", "media_id" => "post-2", "title" => caption } ] })
      items = turn_items

      assert_equal [ "1. Zara Knit Polo Sweater (Rs 8500, in stock (our post), Burgundy, S, new in these messages)",
        "2. Zara Soft Touch Top (Rs 3800, in stock (our post), Light Grey, S, new in these messages)",
        "3. (for an item in a photo or described in these messages, if there is one)" ], items.prompt_lines

      lead = items.record!(facts: facts("wants_to_buy" => "yes", "wants_items" => [ 1, 2 ]), phone_given: false)

      assert_equal [ [ "Zara Knit Polo Sweater", BigDecimal("8500"), "PKR", "Burgundy, S", "wants", "post-2" ],
        [ "Zara Soft Touch Top", BigDecimal("3800"), "PKR", "Light Grey, S", "wants", "post-2" ] ],
        lead.customer_items.map { |item| [ item.name, item.price, item.currency, item.variant, item.status, item.media_id ] }
    end

    test "wanting a post with several items without saying which picks none, so the AI asks" do
      caption = "Knit Sweater\nPrice Rs8,500\n\nSoft Top\nPrice Rs3,800"
      create_dm!(@conversation, :customer, "need this", payload: { "shared_content" => [ { "content_type" => "post", "media_id" => "post-3", "title" => caption } ] })

      lead = turn_items.record!(facts: facts("wants_to_buy" => "yes"), phone_given: false)

      assert_equal %w[asked asked], lead.customer_items.map(&:status)
    end

    test "a screenshot adds an item next to the older ones instead of replacing them" do
      create_dm!(@conversation, :customer, nil, payload: { "external_product_links" => [ "https://www.example.co.uk/scarf" ] })
      turn_items.record!(facts: facts, phone_given: false)
      mark_answered
      create_dm!(@conversation, :customer, "and this?")

      lead = turn_items.record!(facts: facts("photo_item" => "Leather Gloves", "photo_price" => "29.00", "photo_currency" => "GBP",
        "image_description" => "Black leather gloves"), phone_given: false)

      assert_equal [ [ 1, "link", nil ], [ 2, "screenshot", "Leather Gloves" ] ], lead.customer_items.map { |item| [ item.number, item.source, item.name ] }
      assert_equal "Black leather gloves", lead.customer_items.last.description
    end

    test "the customer picks items by number, and declines others" do
      lead = lead_with_items("Wool Scarf", "Leather Gloves", "Beanie")
      create_dm!(@conversation, :customer, "I want the gloves and the beanie, not the scarf")

      turn_items.record!(facts: facts("wants_to_buy" => "yes", "wants_items" => [ 2, 3 ], "declined_items" => [ 1 ]), phone_given: false)

      assert_equal %w[declined wants wants], lead.customer_items.reload.map(&:status)
    end

    test "wanting nothing at all turns down every item" do
      lead = lead_with_items("Wool Scarf", "Leather Gloves")
      lead.customer_items.first.update!(status: "wants")
      create_dm!(@conversation, :customer, "no thanks, I don't want anything")

      turn_items.record!(facts: facts("refused" => "purchase", "wants_to_buy" => "no"), phone_given: false)

      assert_equal %w[declined declined], lead.customer_items.reload.map(&:status)
    end

    test "wanting to buy without a number, or sending a phone number, means the newest item" do
      lead = lead_with_items("Wool Scarf", "Leather Gloves")
      create_dm!(@conversation, :customer, "0300 0000000")

      turn_items.record!(facts: facts, phone_given: true)

      assert_equal %w[asked wants], lead.customer_items.reload.map(&:status)
    end

    test "a described item is added once, and a size goes on the wanted item" do
      create_dm!(@conversation, :customer, "do you have black leather wallets? I want one in brown")
      lead = turn_items.record!(facts: facts("new_items" => [ { "name" => "leather wallet" } ], "wants_to_buy" => "yes", "sizes" => [ { "item" => 1, "size" => "brown" } ]), phone_given: false)
      mark_answered
      create_dm!(@conversation, :customer, "the leather wallet please")
      turn_items.record!(facts: facts("new_items" => [ { "name" => "Leather Wallet" } ]), phone_given: false)

      item = lead.customer_items.reload.sole
      assert_equal [ "description", "unknown", "wants", "brown" ], [ item.source, item.order_type, item.status, item.variant ]
    end

    test "two items described in one message are two items, each with its shade, and both are wanted" do
      create_dm!(@conversation, :customer, "I want the Velvet foundation in 22N and the concealer in 12B")
      described = [ { "name" => "Velvet foundation", "size" => "22N" }, { "name" => "Velvet concealer", "size" => "12B" } ]

      lead = turn_items.record!(facts: facts("new_items" => described, "wants_to_buy" => "yes", "wants_items" => [ 1 ]), phone_given: false)

      assert_equal [ [ 1, "Velvet foundation", "22N", "wants" ], [ 2, "Velvet concealer", "12B", "wants" ] ],
        lead.customer_items.order(:number).map { |item| [ item.number, item.name, item.variant, item.status ] }

      mark_answered
      create_dm!(@conversation, :customer, "actually the foundation in 24W")
      turn_items.record!(facts: facts("new_items" => [ { "name" => "velvet foundation", "size" => "24W" } ]), phone_given: false)

      assert_equal %w[24W 12B], lead.customer_items.reload.order(:number).map(&:variant)
    end

    test "a link that names the photo's item goes on it even if the AI missed it, also when the page can't be read" do
      lead = lead_with_items("Red Leather Handbag")
      lead.customer_items.sole.update!(source: "screenshot", url: nil)
      create_dm!(@conversation, :customer, "here", payload: { "external_product_links" => [ "https://www.example.co.uk/red-leather-handbag/p1" ] })

      turn_items.record!(facts: facts, phone_given: false)

      assert_equal "https://www.example.co.uk/red-leather-handbag/p1", lead.customer_items.reload.sole.url
    end

    test "a link that names another product is a new item even if the AI says it is the photo's" do
      lead = lead_with_items("Red Leather Handbag")
      lead.customer_items.sole.update!(source: "screenshot", url: nil)
      create_dm!(@conversation, :customer, "this too", payload: { "external_product_links" => [ "https://www.example.co.uk/p2" ] })
      prices = [ { "link" => "https://www.example.co.uk/p2", "found" => true, "name" => "Silk Scarf", "amount" => "40", "currency" => "GBP" } ]

      turn_items(link_prices: prices).record!(facts: facts("link_for_item" => 1), phone_given: false)

      assert_equal [ "Red Leather Handbag", "Silk Scarf" ], lead.customer_items.reload.order(:number).map(&:name)
    end

    test "the screenshot asked for after an unreadable link fills in that link's item, unless it is another product" do
      photo = { "photo_item" => "Wool Coat", "photo_price" => "85.00", "photo_currency" => "GBP" }
      create_dm!(@conversation, :customer, nil, payload: { "external_product_links" => [ "https://www.example.co.uk/wool-coat/p1" ] })
      lead = turn_items.record!(facts: facts, phone_given: false)
      mark_answered
      create_dm!(@conversation, :customer, "here")

      turn_items.record!(facts: facts(photo.merge("wants_items" => [ 2 ])), phone_given: false)

      coat = lead.customer_items.reload.sole
      assert_equal [ "Wool Coat", BigDecimal("85"), "GBP", "wants", "https://www.example.co.uk/wool-coat/p1" ],
        coat.values_at(:name, :price, :currency, :status, :url)

      create_dm!(@conversation, :customer, nil, payload: { "external_product_links" => [ "https://www.example.co.uk/silk-scarf/p2" ] })
      turn_items.record!(facts: facts, phone_given: false)
      mark_answered
      create_dm!(@conversation, :customer, "and this")
      turn_items.record!(facts: facts(photo.merge("photo_item" => "Leather Tote")), phone_given: false)

      assert_equal [ "Wool Coat", nil, "Leather Tote" ], lead.customer_items.reload.order(:number).map(&:name)
    end

    test "each item keeps its own shade, and a part of a saved colour and size doesn't replace it" do
      lead = lead_with_items("Foundation", "Concealer", "Polo Sweater")
      lead.customer_items.last.update!(variant: "Burgundy, S")
      create_dm!(@conversation, :customer, "foundation in 22N and concealer in 12B, sweater in S")

      turn_items.record!(facts: facts("sizes" => [ { "item" => 1, "size" => "22N" }, { "item" => 2, "size" => "12B" }, { "item" => 3, "size" => "S" },
        { "item" => 40, "size" => "XL" } ]), phone_given: false)

      assert_equal [ "22N", "12B", "Burgundy, S" ], lead.customer_items.reload.map(&:variant)
    end

    test "the link of a photo's item goes on that item, and the link of another item is a new one" do
      lead = lead_with_items("Leather Tote")
      tote = lead.customer_items.sole
      tote.update!(source: "screenshot", url: nil, order_type: "unknown", description: "Brown bag")
      create_dm!(@conversation, :customer, "here", payload: { "external_product_links" => [ "https://www.example.co.uk/tote" ] })
      prices = [ { "link" => "https://www.example.co.uk/tote", "found" => true, "name" => "Leather Tote Bag", "amount" => "45.00", "currency" => "GBP" } ]

      turn_items(link_prices: prices).record!(facts: facts("link_for_item" => 1, "wants_items" => [ 2 ]), phone_given: false)

      assert_equal [ "https://www.example.co.uk/tote", "Leather Tote Bag", BigDecimal("45"), "GBP", "custom", "wants", "Brown bag" ],
        lead.customer_items.reload.sole.values_at(:url, :name, :price, :currency, :order_type, :status, :description)

      mark_answered
      create_dm!(@conversation, :customer, "and this", payload: { "external_product_links" => [ "https://www.example.co.uk/scarf" ] })
      turn_items.record!(facts: facts, phone_given: false)

      assert_equal 2, lead.customer_items.reload.count
    end

    test "no lead is opened for a chat with no item and no number" do
      create_dm!(@conversation, :customer, "hi")

      assert_nil turn_items.record!(facts: facts("wants_to_buy" => "yes"), phone_given: false)
      assert_nil @conversation.open_lead
    end

    test "items from earlier visits are listed for the AI" do
      lead = lead_with_items("Beanie")
      lead.customer_items.first.update!(status: "ordered")
      lead.close!
      create_dm!(@conversation, :customer, "same one in grey?")

      assert_match(/\A2\. Beanie: ordered, /, turn_items.earlier_lines.join)
    end

    test "an item from an earlier visit can be wanted again, and joins this visit" do
      old_lead = lead_with_items("Beanie")
      old_lead.close!
      create_dm!(@conversation, :customer, "I want the beanie again")
      items = turn_items

      assert_equal [ "2. Beanie" ], items.earlier_lines.map { |line| line.split(":").first }

      lead = items.record!(facts: facts("wants_items" => [ 2 ], "wants_to_buy" => "yes"), phone_given: false)

      copy = lead.customer_items.sole
      assert_not_equal old_lead, lead
      assert_equal [ "Beanie", "wants", 1 ], [ copy.name, copy.status, copy.number ]
    end

    test "a link alone is wanted for the bot, but the time they said so is saved only once they do" do
      create_dm!(@conversation, :customer, "https://www.example.co.uk/scarf", payload: { "external_product_links" => [ "https://www.example.co.uk/scarf" ] })
      lead = turn_items.record!(facts: facts("wants_to_buy" => "yes", "wants_items" => [ 1 ]), phone_given: false)
      assert_equal "wants", lead.customer_items.sole.status
      assert_nil lead.wanted_at

      mark_answered
      create_dm!(@conversation, :customer, "how much is delivery?")
      assert_nil turn_items.record!(facts: facts, phone_given: false).wanted_at

      mark_answered
      create_dm!(@conversation, :customer, "ok I want it")
      assert turn_items.record!(facts: facts("wants_to_buy" => "yes"), phone_given: false).wanted_at
    end

    test "a past item comes back only when the customer's words point to it" do
      lead_with_items("Beanie").close!
      create_dm!(@conversation, :customer, "House 1, Street 2, Model Town")

      assert_nil turn_items.record!(facts: facts("wants_items" => [ 2 ], "wants_to_buy" => "yes"), phone_given: false)

      mark_answered
      create_dm!(@conversation, :customer, "same one as last time please")
      assert_equal [ "Beanie" ], turn_items.record!(facts: facts("wants_items" => [ 2 ]), phone_given: false).customer_items.map(&:name)
    end

    private

    def turn_items(link_prices: [])
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: @conversation.reload).call
      TurnItems.new(conversation: @conversation, batch: batch, link_prices: link_prices)
    end

    def facts(overrides = {})
      Ai::OutputValidator.neutral_facts("english").merge(overrides)
    end

    def mark_answered
      @conversation.update!(last_ai_processed_message_id: @conversation.instagram_messages.maximum(:id))
    end

    def lead_with_items(*names)
      lead = @conversation.open_lead!
      names.each do |name|
        lead.customer_items.create!(instagram_contact: @conversation.instagram_contact, instagram_conversation: @conversation,
          number: lead.next_item_number, source: "screenshot", order_type: "custom", name: name)
      end
      lead
    end
  end
end
