require "test_helper"

module Instagram
  class CheckConnectionJobTest < ActiveJob::TestCase
    include ActionMailer::TestHelper

    setup { @account = connected_account }

    test "flags a connection Meta rejects and clears it once it works" do
      check_with { raise MetaGraph::Error.new("token has expired", code: 190) }
      assert_includes @account.reload.connection_warning, "stopped accepting"
      assert_enqueued_emails 1

      check_with { {} }
      assert_nil @account.reload.connection_warning
    end

    test "warns a week before expiry" do
      @account.update!(token_expires_at: 3.days.from_now)
      assert_enqueued_emails(1) { check_with { {} } }
      assert_includes @account.connection_warning, "expires on"
    end

    test "a temporary Meta outage is not reported as a broken connection" do
      assert_raises(MetaGraph::TransientError) { check_with { raise MetaGraph::TransientError, "busy" } }
      assert_nil @account.reload.connection_error
    end

    private

    def check_with(&block)
      client = Object.new
      client.define_singleton_method(:get) { |*, **| block.call }
      MetaGraph::Client.stub(:new, ->(**) { client }) { CheckConnectionJob.perform_now }
    end
  end
end
