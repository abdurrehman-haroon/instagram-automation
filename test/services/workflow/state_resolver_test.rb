require "test_helper"

module Workflow
  class StateResolverTest < ActiveSupport::TestCase
    test "with no item, wanting to buy asks which item" do
      assert_equal "needs_product_reference", resolve(facts: { "wants_to_buy" => "yes" })["stage"]
      assert_equal "new_or_unclear", resolve["stage"]
    end

    test "an item not yet wanted waits for interest, then the details are collected one by one" do
      conversation = create_conversation!
      lead = conversation.open_lead!
      item = add_item(lead)

      assert_equal "needs_buyer_intent", resolve(lead: lead)["stage"]
      item.update!(status: "wants")
      assert_equal "needs_phone", resolve(lead: lead)["stage"]
      conversation.instagram_contact.update!(phone_number: "+923000000000")
      assert_equal "needs_city", resolve(lead: lead)["stage"]
      conversation.instagram_contact.update!(city: "Karachi")
      assert_equal "needs_address", resolve(lead: lead)["stage"]
    end

    test "a ready lead is ready for the team" do
      lead = create_conversation!.open_lead!
      lead.update!(stage: "ready")

      assert_equal "ready_for_human", resolve(lead: lead)["stage"]
    end

    test "declining everything closes politely" do
      lead = create_conversation!.open_lead!
      add_item(lead, status: "declined")

      assert_equal "soft_closed", resolve(lead: lead, facts: { "wants_to_buy" => "no", "refused" => "purchase" })["stage"]
    end

    test "after a refused detail the bot moves on to the next one, and with all settled the team takes over" do
      lead = create_conversation!.open_lead!
      add_item(lead, status: "wants")

      no_phone = resolve(lead: lead, facts: { "refused" => "phone" })
      assert_equal "needs_city", no_phone["stage"]

      lead.instagram_contact.update!(city: "Lahore")
      lead.confirm_details!(%w[city])
      asked_twice = resolve(lead: lead, current: no_phone.merge("ask_counts" => { "address" => 2 }))
      assert_equal "ready_for_human", asked_twice["stage"]
      assert_equal %w[phone address], StateResolver.settled(asked_twice)
    end

    test "turning down one item while wanting another keeps the sale going" do
      lead = create_conversation!.open_lead!
      add_item(lead, status: "wants")
      add_item(lead, status: "declined")

      assert_equal "needs_phone", resolve(lead: lead, facts: { "declined_items" => [ 2 ] })["stage"]
    end

    test "a refused address is remembered until they give one" do
      refused = resolve(facts: { "refused" => "address" })
      assert_equal [ "address" ], refused["refused"]

      assert_empty resolve(current: refused, facts: { "address" => "House 1, Street 2" })["refused"]
    end

    test "asking for the address or more items is counted, so it is not asked forever" do
      first = resolve(facts: { "asked" => "address" })
      second = resolve(current: first, facts: { "asked" => "more_items" })

      assert_equal "more_items", second["last_asked"]
      assert_equal({ "address" => 1, "more_items" => 1 }, second["ask_counts"])
    end

    test "a detail asked twice is settled only once the second ask goes unanswered" do
      second_ask = { "ask_counts" => { "city" => 2 }, "last_asked" => "city", "refused" => [] }

      assert_empty StateResolver.settled(second_ask)
      assert_equal [ "city" ], StateResolver.settled(second_ask.merge("last_asked" => nil))
    end

    test "syncs workflow stage to conversation status and disposition" do
      contact = InstagramContact.create!(ig_scoped_user_id: "stage-sync-user")
      active = InstagramConversation.status_by_slug!("active")
      conversation = InstagramConversation.create!(
        instagram_contact: contact,
        status: active,
        disposition: active.dispositions.active.find_by(slug: "general")
      )
      conversation.update!(stage: "needs_phone")
      conversation.apply_workflow_status!

      assert_equal "needs_customer_details", conversation.status.slug
      assert_equal "needs_phone", conversation.disposition.slug
    end

    test "every stage has its status and a disposition of the same name" do
      Status.ensure_conversation_defaults_for!

      InstagramConversation::STATUS_BY_STAGE.each do |stage, status_slug|
        status = InstagramConversation.status_by_slug!(status_slug)
        assert status.dispositions.active.exists?(slug: stage), "#{status_slug} has no #{stage} disposition"
      end
      assert_equal InstagramConversation::STAGES.sort, InstagramConversation::STATUS_BY_STAGE.keys.sort
    end

    test "conversation defaults include workflow statuses and stage dispositions" do
      Status.ensure_conversation_defaults_for!

      assert InstagramConversation.statuses.exists?(slug: "needs_reference")
      assert InstagramConversation.statuses.exists?(slug: "needs_customer_details")
      assert InstagramConversation.statuses.exists?(slug: "human_review_recommended")
      assert InstagramConversation.statuses.exists?(slug: "ready_for_human_followup")
      assert InstagramConversation.statuses.exists?(slug: "handoff_active")
      assert InstagramConversation.statuses.exists?(slug: "soft_closed")

      needs_details = InstagramConversation.status_by_slug!("needs_customer_details")
      needs_reference = InstagramConversation.status_by_slug!("needs_reference")
      soft_closed = InstagramConversation.status_by_slug!("soft_closed")

      assert needs_details.dispositions.active.exists?(slug: "needs_phone")
      assert needs_details.dispositions.active.exists?(slug: "needs_city")
      assert needs_reference.dispositions.active.exists?(slug: "needs_product_reference")
      assert soft_closed.dispositions.active.exists?(slug: "soft_closed")
    end

    private

    def resolve(**options)
      resolver_for(**options).call
    end

    def resolver_for(current: InstagramConversation.new.chat_state, details: {}, facts: {}, lead: nil)
      contact = lead&.instagram_contact || InstagramContact.new
      StateResolver.new(current_state: current, details: details, facts: facts, lead: lead, contact: contact)
    end

    def add_item(lead, status: "asked")
      lead.customer_items.create!(instagram_contact: lead.instagram_contact, instagram_conversation: lead.instagram_conversation,
        number: lead.next_item_number, source: "description", name: "Red leather bag", status: status)
    end
  end
end
