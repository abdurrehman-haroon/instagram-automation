require "test_helper"

class PublicAccessTest < ActionDispatch::IntegrationTest
  setup { SessionsController::ATTEMPTS.clear }
  teardown { SessionsController::ATTEMPTS.clear }

  test "sign-in is blocked after too many attempts, even with the right password" do
    connected_account
    credentials = { email: InstagramAccount.singleton.email, password: "password123" }
    SessionsController::MAX_ATTEMPTS.times do
      post login_path, params: credentials.merge(password: "wrong-password")
      assert_response :unprocessable_entity
    end

    post login_path, params: credentials
    assert_response :too_many_requests
    assert_includes response.body, "Too many sign-in attempts"

    travel 6.minutes do
      post login_path, params: credentials
      assert_redirected_to root_path
    end
  end

  test "public pages never show the sign-in email" do
    email = connected_account.email

    [ privacy_path, terms_path, data_deletion_path ].each do |path|
      with_env("PUBLIC_CONTACT_EMAIL" => nil) { get path }
      assert_response :success
      assert_not_includes response.body, email
      with_env("PUBLIC_CONTACT_EMAIL" => "hello@example.com") { get path }
      assert_includes response.body, "hello@example.com"
    end
  end

  test "seeding creates no login, so the first visitor sets one up" do
    load Rails.root.join("db/seeds/instagram_account_business_content.rb")

    assert InstagramAccount.singleton.persisted?
    assert InstagramAccount.singleton.password_digest.blank?
    post setup_path, params: { instagram_account: { email: "owner@example.com", password: "new-password", password_confirmation: "new-password" } }
    assert_redirected_to root_path
    assert InstagramAccount.singleton.authenticate("new-password")
  end
end
