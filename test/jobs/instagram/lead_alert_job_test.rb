require "test_helper"

module Instagram
  class LeadAlertJobTest < ActiveSupport::TestCase
    test "emails the team what is known about the lead" do
      connected_account
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923000000000")

      LeadAlertJob.perform_now(conversation.id, "contactable")

      mail = ActionMailer::Base.deliveries.sole
      assert_includes mail.subject, "phone number"
      assert_includes mail.body.to_s, "+923000000000"
    end
  end
end
