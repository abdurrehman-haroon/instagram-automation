ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

# A developer's .env may switch sending off, which would change what these tests see.
ENV.delete("INSTAGRAM_SEND_REPLIES")
require "minitest/mock"

# Turn tests share posts, and reading a post's caption would call Instagram. Tests put the captions they need here.
module TestPostCaptions
  CAPTIONS = {}

  def fetch_caption(media_id)
    caption = CAPTIONS[media_id]
    caption.is_a?(Exception) ? raise(caption) : caption
  end
end
Instagram::OwnPostDetails.prepend(TestPostCaptions)

# Our own posts and reels, for Instagram::SharedReels.
module TestOwnMedia
  MEDIA = []

  def fetch_media
    MEDIA.first.is_a?(Exception) ? raise(MEDIA.first) : MEDIA
  end
end
Instagram::SharedReels.prepend(TestOwnMedia)

# What the AI reads from a description it forgot to report, in order. Empty means no item.
module TestDescribedItems
  AI_ANSWERS = []

  def ask_ai(_text)
    AI_ANSWERS.shift
  end
end
Ai::DescribedItems.prepend(TestDescribedItems)

# Tests never open real web pages: CustomOrders::LinkPrice reads these, by link. Any other link is blocked.
module TestProductPages
  PAGES = {}
  # What the AI answers for a page without product data, in order. Empty means it finds no price.
  AI_ANSWERS = []

  def ask_ai(_page_text)
    AI_ANSWERS.shift
  end

  def fetch_page(link)
    page = PAGES.fetch(link) { raise CustomOrders::PageFetcher::Refused, "status 403" }
    page.is_a?(Exception) ? raise(page) : page
  end
end
CustomOrders::LinkPrice.prepend(TestProductPages)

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
      account.update!(ig_user_id: "17841400000000000", access_token: "account-token", token_expires_at: 30.days.from_now, email: email)
    end
  end

  def admin_user
    User.find_or_create_by!(email: "admin@example.com") { |user| user.assign_attributes(role: "admin", password: "password123") }
  end

  def owner_user
    User.find_or_create_by!(email: "owner@example.com") { |user| user.assign_attributes(role: "owner", password: "password123") }
  end

  # Signs in as an admin by default, and returns the connected account, which most tests need.
  def sign_in_account(user = admin_user)
    SessionsController::ATTEMPTS.clear
    post "/login", params: { email: user.email, password: "password123" }
    assert_redirected_to user.home_path
    connected_account
  end

  def with_env(values)
    old_values = values.keys.to_h { |key| [ key, ENV[key] ] }
    values.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    yield
  ensure
    old_values.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end
end

class ActiveSupport::TestCase
  def create_conversation!(ig_id: "customer-#{SecureRandom.hex(4)}", **attributes)
    contact = InstagramContact.create!(ig_scoped_user_id: ig_id)
    InstagramConversation.create!(instagram_contact: contact, started_at: 1.day.ago, **attributes)
  end

  def create_dm!(conversation, role, content, at: Time.current, payload: {}, webhook: nil, status: nil)
    inbound = role.to_s == "customer"
    status = InstagramMessage.status_by_slug!(status || (inbound ? "message_received" : "message_sent"))
    InstagramMessage.create!(
      instagram_contact: conversation.instagram_contact, instagram_conversation: conversation,
      direction: inbound ? "inbound" : "outbound", role: role, content: content, payload: payload,
      platform_message_id: webhook&.message_id || "mid-#{SecureRandom.hex(4)}", incoming_webhook: webhook,
      status: status, disposition: (status.dispositions.first if status.requires_disposition?),
      received_at: (at if inbound), sent_at: (at unless inbound)
    )
  end

  def create_webhook!(event, type: "message", id: "mid-#{SecureRandom.hex(4)}")
    IncomingWebhook.create!(
      source: "meta_instagram", object_type: "instagram", event_type: type, entry_id: "entry-1", message_id: id,
      received_at: Time.current, payload: { "entry" => { "id" => "entry-1" }, "event" => event }
    )
  end
end
