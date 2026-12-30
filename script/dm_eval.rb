# Plays the made-up chats in test/dm_chats.yml through the real DM flow and the real AI model.
# It uses your Groq quota, sends nothing to Instagram and keeps nothing in the database.
#
#   RAILS_ENV=test INSTAGRAM_SEND_REPLIES=false bin/rails runner script/dm_eval.rb [chat name]
# Set EVAL_SHOW=1 to print every chat, not just the failing ones, and EVAL_FACTS=1 to print what the AI reported.
#
# To try one model only, set EVAL_MODEL, such as EVAL_MODEL=groq:openai/gpt-oss-20b.
# The business content is the real one from db/seeds, so the chats check real answers.
abort "Run this with RAILS_ENV=test and INSTAGRAM_SEND_REPLIES=false" unless Rails.env.test? && ENV["INSTAGRAM_SEND_REPLIES"] == "false"

ActiveJob::Base.queue_adapter = :test
ActionMailer::Base.delivery_method = :test
$stdout.sync = true
Langchain.logger.level = :fatal

USAGE = []
module RecordUsage
  def call
    reply = super
    USAGE << reply["llm_metadata"] if reply
    puts "  facts (#{reply.dig("llm_metadata", "model")}): #{reply["facts"].compact_blank}" if reply && ENV["EVAL_FACTS"].present?
    reply
  end
end
Ai::ReplyComposer.prepend(RecordUsage)

# A chat's "caption" stands in for the caption Instagram would return for one of our own posts.
CAPTIONS = {}
module EvalCaptions
  def fetch_caption(media_id)
    CAPTIONS[media_id]
  end
end
Instagram::OwnPostDetails.prepend(EvalCaptions)

# A chat's "own_reel" or "reel" is a shared reel's caption, from our page or another one.
OWN_REELS = []
module EvalOwnMedia
  def fetch_media
    OWN_REELS
  end
end
Instagram::SharedReels.prepend(EvalOwnMedia)

# A chat's "pages" stand in for the product pages behind its links; any other link is treated as blocked.
PAGES = {}
module EvalPages
  def fetch_page(link)
    PAGES.fetch(link) { raise CustomOrders::PageFetcher::Refused, "status 403" }
  end
end
CustomOrders::LinkPrice.prepend(EvalPages)

# A chat's "photo" is a made-up picture in test/fixtures/files/dm_photos, given to the vision model as it is.
module EvalPhotos
  def image_urls
    return super if payload["eval_photo"].blank?

    picture = Rails.root.join("test/fixtures/files/dm_photos", payload["eval_photo"]).binread
    [ "data:image/png;base64,#{Base64.strict_encode64(picture)}" ]
  end
end
InstagramMessage.prepend(EvalPhotos)

def customer_message(conversation, turn)
  turn = { "text" => turn } if turn.is_a?(String)
  payload = {}
  if turn["post"]
    media_id = "post-#{SecureRandom.hex(4)}"
    CAPTIONS[media_id] = turn["caption"]
    payload["shared_content"] = [ { "content_type" => "post", "media_id" => media_id, "title" => turn["post"] } ]
  end
  if (caption = turn["own_reel"] || turn["reel"])
    code = SecureRandom.hex(4)
    link = "https://www.instagram.com/reel/#{code}/"
    OWN_REELS << { "id" => "own-#{code}", "permalink" => link } if turn["own_reel"]
    Rails.cache.delete("instagram/own_media_codes/#{InstagramAccount.singleton.ig_user_id}")
    payload["shared_content"] = [ { "content_type" => "reel", "media_id" => "video-#{code}", "title" => caption, "asset_url" => link } ]
  end
  payload["eval_photo"] = turn["photo"] if turn["photo"]
  links = Array(turn["links"] || turn["link"])
  payload["external_product_links"] = links if links.any?
  PAGES.merge!(turn["pages"].to_h)

  InstagramMessage.create!(
    instagram_contact: conversation.instagram_contact, instagram_conversation: conversation, direction: "inbound",
    role: :customer, platform_message_id: "eval-#{SecureRandom.hex(6)}", content: turn["text"], payload: payload,
    status: InstagramMessage.status_by_slug!("message_received"), received_at: Time.current
  )
end

# "team" is what someone on the team wrote, and "team_reel" a reel they shared without a word.
def team_message(conversation, turn)
  InstagramMessage.create!(
    instagram_contact: conversation.instagram_contact, instagram_conversation: conversation, direction: "outbound", role: :human,
    platform_message_id: "eval-#{SecureRandom.hex(6)}", content: turn["team"], message_type: turn["team_reel"] ? "shared_post" : "text",
    payload: { "shared_content" => ([ { "content_type" => "reel", "title" => turn["team_reel"] } ] if turn["team_reel"]) }.compact,
    status: InstagramMessage.status_by_slug!("message_sent"), sent_at: Time.current
  )
  conversation.instagram_contact.update!(maybe_personal_at: Time.current) if conversation.only_shared_by_team?
end

def answer(message, account)
  Dms::ProcessAiTurn.new(inbound_message: message, account: account).call
rescue Faraday::TooManyRequestsError => error
  wait = error.response&.dig(:headers, "retry-after").to_i
  # The message names the limit that was hit, which is worth seeing once.
  unless @limit_shown
    puts "  (rate limit: #{error.response&.dig(:body).to_s[/on .*?Limit \d+/]})"
    @limit_shown = true
  end
  sleep(wait.positive? ? wait + 1 : 30)
  retry
end

ASKS = { "city" => /city|shehar|شہر/i, "address" => /address|pata|ایڈریس|پتہ/i }.freeze

# The newest lead's stage, closed ones included, since a ready lead may be closed by a later reset. Browsing is not a lead.
def lead_stage(conversation)
  stage = conversation.leads.newest_first.first&.stage
  stage.nil? || stage == "browsing" ? "none" : stage
end

def failures(expect, conversation, replies)
  conversation.reload
  last = replies.last.to_s
  expect.filter_map do |key, wanted|
    got = case key
    when "lead" then lead_stage(conversation)
    when "handoff" then conversation.handoff_active?
    when "city" then conversation.instagram_contact.reload.city || "none"
    # The bot stayed quiet, and asks the team whether this is a friend.
    when "personal" then conversation.instagram_contact.reload.maybe_personal?
    when "items" then conversation.customer_items.count
    when "wanted" then conversation.customer_items.where(status: "wants").count
    when "sizes" then conversation.customer_items.order(:number).map(&:variant).join(" | ").match?(/#{wanted}/i) ? wanted : conversation.customer_items.order(:number).map { |item| "#{item.name}: #{item.variant}" }
    when "quantities" then conversation.customer_items.order(:number).map(&:quantity).join(" | ").match?(/\A#{wanted}\z/) ? wanted : conversation.customer_items.order(:number).map(&:quantity).join(" | ")
    when "language" then conversation.instagram_contact.reload.language || "unknown"
    # Sent to the other page: the last reply was that page's fixed redirect.
    when "kind"
      last_reply = conversation.instagram_messages.assistant_scope.order(:id).last
      last_reply && last_reply.llm_metadata.key?("other_page") ? "other_page" : "none"
    when "refused" then conversation.refused.include?(wanted) ? wanted : conversation.refused.join(",")
    when "asks" then last.match?(ASKS.fetch(wanted, /#{wanted}/i)) ? wanted : "not asked"
    when "no_question" then !last.match?(/[?؟]/)
    when "in_reply" then last.match?(Regexp.new(wanted, Regexp::IGNORECASE)) ? wanted : "not found"
    when "not_in_reply" then last.match?(Regexp.new(wanted, Regexp::IGNORECASE)) ? "found in reply" : wanted
    end
    "#{key}: wanted #{wanted}, got #{got}" unless got.to_s.casecmp?(wanted.to_s)
  end
end

chats = YAML.load_file(Rails.root.join("test/dm_chats.yml"))
chats = chats.select { |chat| ARGV.include?(chat["name"]) } if ARGV.any?
passed = 0

chats.each do |chat|
  # joinable: false lets after_commit run, which is when message payloads are saved.
  ActiveRecord::Base.transaction(joinable: false) do
    Status.ensure_conversation_defaults_for!
    Status.ensure_message_defaults_for!
    # The same models and rules as in production.
    load Rails.root.join("db/seeds/dm_settings.rb")
    # EVAL_MODEL is one "provider:model", such as groq:openai/gpt-oss-20b.
    DmSetting.current.update!(ai_models: [ ENV["EVAL_MODEL"] ]) if ENV["EVAL_MODEL"].present?
    DmSetting.current.update!(other_page_username: "home.example")
    account = InstagramAccount.singleton
    account.update!(ig_user_id: "17841400000000000", access_token: "eval", email: "owner@example.com")
    account.business_content&.destroy
    account.reload
    load Rails.root.join("db/seeds/instagram_account_business_content.rb")
    # saved: details from a past visit, for a returning customer.
    contact = InstagramContact.create!(ig_scoped_user_id: "eval-customer", **chat.fetch("saved", {}).symbolize_keys)
    conversation = InstagramConversation.create!(instagram_contact: contact, started_at: 1.hour.ago)

    replies = []
    chat["messages"].each do |turn|
      if turn.is_a?(Hash) && (turn["team"] || turn["team_reel"])
        team_message(conversation, turn)
        next replies << "(team)"
      end
      message = customer_message(conversation.reload, turn)
      next if conversation.handoff_active?

      answer(message, account)
      reply = conversation.instagram_messages.outbound_scope.order(:id).last&.content.to_s
      replies << reply.delete_suffix("\n\n#{Dms::ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER}")
    end

    problems = failures(chat["expect"], conversation.reload, replies)
    passed += 1 if problems.empty?
    puts "#{problems.empty? ? "PASS" : "FAIL"} #{chat["name"]}"
    if problems.any? || ENV["EVAL_SHOW"].present?
      problems.each { |problem| puts "  #{problem}" }
      chat["messages"].zip(replies).each { |turn, reply| puts "  customer: #{turn.is_a?(Hash) ? turn["text"] : turn}\n  bot: #{reply}" }
    end
    raise ActiveRecord::Rollback
  end
rescue StandardError => error
  # Groq explains a 400 in the response body, such as a reply that broke the JSON schema.
  body = error.respond_to?(:response) ? error.response&.dig(:body).to_s[0, 300] : nil
  puts "ERROR #{chat["name"]}: #{error.class}: #{error.message[0, 300]} #{body}"
end

average = ->(key) { USAGE.empty? ? 0 : USAGE.sum { |usage| usage[key].to_i } / USAGE.size }
puts "\n#{passed}/#{chats.size} chats passed, #{USAGE.size} AI calls"
puts "average tokens per call: input #{average.call("prompt_tokens")} (cached #{average.call("cached_tokens")}), output #{average.call("completion_tokens")}"
