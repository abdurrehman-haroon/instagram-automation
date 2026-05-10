ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "minitest/mock"

ActiveJob::Base.queue_adapter = :test

class ActiveSupport::TestCase
  parallelize(workers: 1)

  setup do
    Status.ensure_conversation_defaults_for!
    Status.ensure_message_defaults_for!
    Status.ensure_comment_reply_defaults_for!
    ActionMailer::Base.deliveries.clear
  end

  def connected_account(email: "owner@example.com")
    InstagramAccount.singleton.tap do |account|
      account.update!(
        ig_user_id: "17841400000000000",
        access_token: "account-token",
        page_access_token: "page-token",
        token_expires_at: 30.days.from_now,
        email: email,
        password: "password123",
        password_confirmation: "password123"
      )
    end
  end

  def sign_in_account(account = connected_account)
    post "/login", params: { email: account.email, password: "password123" }
    assert_redirected_to root_path
    account
  end

  def with_env(values)
    old_values = values.keys.to_h { |key| [key, ENV[key]] }
    values.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    yield
  ensure
    old_values.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end
end
