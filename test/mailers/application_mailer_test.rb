require "test_helper"

class SenderTestMailer < ApplicationMailer
  def ping
    mail(to: "buyer@example.com", subject: "Sender test", body: "Testing sender")
  end
end

class ApplicationMailerTest < ActionMailer::TestCase
  test "uses configured mail from instead of account holder email" do
    connected_account(email: "owner@example.com")

    with_env("MAIL_FROM" => "noreply@dmdealer.xyz", "MAIL_FROM_NAME" => nil) do
      message = SenderTestMailer.ping

      assert_equal [ "noreply@dmdealer.xyz" ], message.from
    end
  end

  test "falls back to dmdealer sender when mail from is not configured" do
    connected_account(email: "owner@example.com")

    with_env("MAIL_FROM" => nil, "MAIL_FROM_NAME" => nil) do
      message = SenderTestMailer.ping

      assert_equal [ "noreply@dmdealer.xyz" ], message.from
    end
  end
end
