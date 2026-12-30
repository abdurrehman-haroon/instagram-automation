require "test_helper"

module Leads
  class FunnelTest < ActiveSupport::TestCase
    test "counts each customer once, at the furthest step they reached, and finds where most stopped" do
      2.times { customer! }
      customer!(stage: "browsing", item: "asked")
      customer!(stage: "interested", item: "wants", wanted_at: Time.current)
      # Confirmed without giving a number, and in two visits.
      twice = customer!(stage: "ready", item: "wants", order_confirmed_at: Time.current)
      twice.open_lead.close!
      lead!(twice, stage: "contactable", item: "wants")
      customer!(at: 40.days.ago)

      funnel = Funnel.new(days: "30")

      assert_equal [ 5, 3, 2, 1, 1, 1 ], funnel.steps.map(&:count)
      assert_equal [ 100, 60, 40, 20, 20, 20 ], funnel.steps.map(&:percent)
      assert_equal [ 2, 1, 1, 0, 0, 0 ], funnel.steps.map(&:stopped)
      assert_equal "Messaged you", funnel.biggest_drop.label
      assert_equal 6, Funnel.new(days: 90).steps.first.count
    end

    test "an order shown but not confirmed stops at that step, and an unknown period means 30 days" do
      customer!(stage: "contactable", item: "wants", order_shown_at: Time.current)
      funnel = Funnel.new(days: "abc")

      assert_equal 30, funnel.days
      assert_equal [ 1, 1, 1, 1, 1, 0 ], funnel.steps.map(&:count)
    end

    test "those who stopped and haven't written for a day have gone quiet, but not those who confirmed" do
      freeze_time
      [ 1.hour, 30.hours, 50.hours ].each { |ago| customer!(at: ago.ago) }
      customer!(at: 3.days.ago, stage: "ready", item: "wants", order_confirmed_at: 3.days.ago)
      funnel = Funnel.new

      assert_equal [ 3, 2, 30.hours ], [ funnel.steps.first.stopped, funnel.steps.first.quiet, funnel.steps.first.quiet_for ]
      assert_equal 2, funnel.gone_quiet
      assert_equal 0, funnel.steps.last.quiet
    end

    test "personal and test chats, and those that look personal, aren't counted" do
      customer!
      customer!(stage: "ready", item: "wants", order_confirmed_at: Time.current).instagram_contact.mark_test!
      customer!(stage: "interested", item: "wants").instagram_contact.mark_personal!
      customer!.instagram_contact.update!(maybe_personal_at: Time.current)

      assert_equal [ 1, 0, 0, 0, 0, 0 ], Funnel.new.steps.map(&:count)
    end

    test "a link alone isn't wanting it, and a number saved later counts on a closed lead" do
      customer!(stage: "interested", item: "wants")
      later = customer!(stage: "interested", item: "wants", wanted_at: Time.current)
      later.open_lead.close!
      later.instagram_contact.save_from_team(phone_number: "03000000000")

      assert_equal [ 2, 2, 1, 1, 0, 0 ], Funnel.new.steps.map(&:count)
    end

    test "an item the team marked ordered is a confirmed order" do
      customer!(at: 3.days.ago, stage: "interested", item: "ordered", wanted_at: 3.days.ago)
      funnel = Funnel.new

      assert_equal [ 1, 1, 1, 1, 1, 1 ], funnel.steps.map(&:count)
      assert_equal 0, funnel.gone_quiet
    end

    test "customers who only asked about an earlier order are counted apart, unless they want something new" do
      customer!
      customer!.update!(asked_about_order_at: Time.current)
      customer!(stage: "browsing", item: "asked").update!(asked_about_order_at: Time.current)
      customer!.tap { |chat| chat.update!(asked_about_order_at: Time.current) }.instagram_contact.mark_test!

      funnel = Funnel.new
      assert_equal [ 2, 1, 0, 0, 0, 0 ], funnel.steps.map(&:count)
      assert_equal 1, funnel.existing_customers
    end

    test "with no customers there is no drop" do
      assert_not Funnel.new.any?
      assert_nil Funnel.new.biggest_drop
    end

    private

    def customer!(at: Time.current, **lead)
      conversation = create_conversation!
      create_dm!(conversation, :customer, "hi", at: at)
      lead!(conversation, **lead) if lead.any?
      conversation
    end

    def lead!(conversation, item:, **attributes)
      lead = conversation.reload.open_lead!
      lead.update!(attributes)
      lead.customer_items.create!(instagram_contact: conversation.instagram_contact, instagram_conversation: conversation, number: 1,
        source: "description", name: "bag", status: item)
    end
  end
end
