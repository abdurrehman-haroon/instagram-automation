require "test_helper"

module Knowledge
  class BusinessNotesTest < ActiveSupport::TestCase
    test "includes the profile and every answered entry" do
      content = InstagramAccountBusinessContent.new(
        profile: { "company_name" => "Shop", "allowed_claims" => [ "a", "b" ], "tone" => "" },
        faq_entries: [ { "title" => "Delivery", "keywords" => [ "shipping" ], "answer" => "Two weeks" }, { "title" => "Unanswered" } ],
        policy_entries: [ { "answer" => "No invented prices" } ]
      )

      notes = BusinessNotes.new(business_content: content).call

      assert_equal [ "Shop profile", "Delivery", "Policy" ], notes.map(&:title)
      assert_equal "Business name: Shop\nAllowed claims: a, b", notes.first.content
      assert_equal "Keywords: shipping\nAnswer: Two weeks", notes.second.content
    end

    test "is empty when there is no business content" do
      assert_empty BusinessNotes.new(business_content: InstagramAccountBusinessContent.new).call
    end

    test "an answer edited in the dashboard reaches the next AI turn" do
      account = connected_account
      conversation = create_conversation!
      message = create_dm!(conversation, :customer, "what are your delivery charges?")
      account.create_business_content!(profile: {}, faq_entries: [ { "title" => "Delivery", "answer" => "Rs 250 flat" } ], policy_entries: [])
      seen = nil
      stop = Class.new(StandardError)

      Ai::ReplyComposer.stub(:new, ->(business_context:, **) { seen = business_context; raise stop }) do
        assert_raises(stop) { Dms::ProcessAiTurn.new(account: account, inbound_message: message).call }
      end

      assert_equal [ "Answer: Rs 250 flat" ], seen.map(&:content)
    end
  end
end
