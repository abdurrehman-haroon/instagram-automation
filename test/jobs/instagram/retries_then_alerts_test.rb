require "test_helper"

module Instagram
  class RetriesThenAlertsTest < ActiveJob::TestCase
    setup do
      @account = connected_account
      @conversation = create_conversation!(ig_id: "customer-1")
      @webhook = create_webhook!({ "sender" => { "id" => "customer-1" }, "message" => { "mid" => "m1", "text" => "price?" } }, id: "m1")
      @message = create_dm!(@conversation, :customer, "price?", webhook: @webhook)
    end

    test "temporary problems are retried, then the team is emailed once" do
      attempts = run_until_done { raise "AI is down" }

      assert_equal RetriesThenAlerts::ATTEMPTS, attempts
      mail = only_mail
      assert_equal "Bot could not reply to customer-1", mail.subject
      assert_includes mail.body.to_s, "price?"
      assert_equal 1, @conversation.instagram_messages.outbound_scope.count
    end

    test "a retry that works sends no email" do
      attempts = 0
      run_until_done { (attempts += 1) < 3 ? raise(MetaGraph::TransientError, "busy") : Dms::ProcessAiTurn::Result.new(status: :processed) }

      assert_equal 3, attempts
      assert_empty ActionMailer::Base.deliveries
    end

    test "permanent Meta errors are not retried" do
      attempts = run_until_done { raise MetaGraph::Error.new("outside allowed window", code: 10) }

      assert_equal 1, attempts
      assert_equal 1, ActionMailer::Base.deliveries.size
      assert_nil @account.reload.connection_error
    end

    test "an expired token alerts about the connection, once a day" do
      2.times { run_until_done { raise MetaGraph::Error.new("token has expired", code: 190) } }

      assert_equal "Instagram connection needs attention", only_mail.subject
      assert_equal "token has expired", @account.reload.connection_error
    end

    private

    def run_until_done(&block)
      attempts = 0
      turn = Object.new
      turn.define_singleton_method(:call) { attempts += 1; block.call }
      Dms::ProcessAiTurn.stub(:new, ->(**) { turn }) do
        perform_enqueued_jobs { ProcessIncomingMessageJob.perform_later(@webhook.id) }
      end
      attempts
    end

    def only_mail
      assert_equal 1, ActionMailer::Base.deliveries.size
      ActionMailer::Base.deliveries.first
    end
  end
end
