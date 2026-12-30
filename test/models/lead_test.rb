require "test_helper"

class LeadTest < ActiveSupport::TestCase
  test "a chat has one open lead, and a new one after it is closed" do
    conversation = create_conversation!
    first = conversation.open_lead!

    assert_equal first, conversation.open_lead!
    first.close!
    second = conversation.open_lead!

    assert_not_equal first, second
    assert_equal conversation.instagram_contact, second.instagram_contact
  end

  test "the stage only goes up, and ready records when" do
    lead = create_conversation!.open_lead!

    lead.raise_stage!("contactable")
    lead.raise_stage!("interested")
    assert_equal "contactable", lead.reload.stage
    assert_nil lead.ready_at

    lead.raise_stage!("ready")
    assert_equal "ready", lead.reload.stage
    assert_not_nil lead.ready_at
  end

  test "ready needs a wanted item, a number, a city and an address" do
    conversation = create_conversation!
    contact = conversation.instagram_contact
    lead = conversation.open_lead!
    item = lead.customer_items.create!(instagram_contact: contact, instagram_conversation: conversation, number: 1, source: "description", name: "Bag")

    assert_equal "browsing", lead.stage_for(contact)
    assert_equal "contactable", lead.stage_for(contact.tap { |c| c.phone_number = "+923000000000" }, phone_given: true)
    assert_equal "browsing", lead.stage_for(contact), "a saved number alone, with nothing wanted"
    item.update!(status: "wants")
    assert_equal "contactable", lead.stage_for(contact)
    contact.city = "Karachi"
    assert_equal "contactable", lead.stage_for(contact)
    contact.address = "House 1, Street 2"
    assert_equal "contactable", lead.stage_for(contact), "saved, but not confirmed in this visit"
    lead.confirm_details!(%w[phone city address])
    assert_equal "ready", lead.stage_for(contact)
  end

  test "a number the team adds moves the open lead to contactable, and never lower or further" do
    conversation = create_conversation!(refused: [ "phone" ])
    contact = conversation.instagram_contact
    closed = conversation.open_lead!
    closed.close!
    lead = conversation.open_lead!
    lead.update!(stage: "interested")
    lead.customer_items.create!(instagram_contact: contact, instagram_conversation: conversation, number: 1, source: "description", name: "Scarf", status: "wants")

    assert contact.save_from_team(city: "Lahore")
    assert_equal "interested", lead.reload.stage

    contact.save_from_team(phone_number: "03000000000", address: "House 1, Street 2")
    assert_equal "contactable", lead.reload.stage
    assert_equal %w[address city phone], lead.confirmed_details.sort
    assert_empty conversation.reload.refused
    assert_equal "browsing", closed.reload.stage

    contact.save_from_team(phone_number: "")
    assert_equal "contactable", lead.reload.stage
    assert_nil contact.reload.phone_number
    assert_nil contact.detail_source(:phone_number)
  end

  test "details saved from an earlier visit need confirming, unless asking was settled" do
    conversation = create_conversation!
    contact = conversation.instagram_contact
    contact.update!(phone_number: "+923000000000", city: "Lahore", address: "House 1, Street 2")
    lead = conversation.open_lead!
    lead.customer_items.create!(instagram_contact: contact, instagram_conversation: conversation, number: 1, source: "description", name: "Bag", status: "wants")

    assert_equal %w[phone city address], lead.unconfirmed_details(contact)
    assert_equal "contactable", lead.stage_for(contact)
    assert_equal "ready", lead.stage_for(contact, settled: %w[confirm])

    assert_equal %w[city address], lead.unconfirmed_details(contact, %w[phone]), "a refused number isn't asked about"
    lead.confirm_details!(%w[city address])
    assert_equal "ready", lead.stage_for(contact, settled: %w[phone]), "the team gets it without the refused number"
    lead.update!(confirmed_details: [])

    lead.confirm_details!(%w[city nonsense])
    assert_equal %w[city], lead.reload.confirmed_details
    assert_equal %w[phone address], lead.unconfirmed_details(contact)
  end

  test "a refused or twice-asked detail counts as settled, so the lead can still be ready" do
    conversation = create_conversation!
    contact = conversation.instagram_contact
    lead = conversation.open_lead!
    lead.customer_items.create!(instagram_contact: contact, instagram_conversation: conversation, number: 1, source: "description", name: "Bag", status: "wants")
    contact.update!(city: "Karachi")

    assert_equal %w[phone address], Lead.missing_details(contact)
    lead.confirm_details!(%w[city])
    assert_equal "interested", lead.stage_for(contact, settled: %w[phone])
    assert_equal "ready", lead.stage_for(contact, settled: %w[phone address])
  end
end
