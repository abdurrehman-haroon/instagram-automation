require "test_helper"

module Ai
  class ReplyComposerContextTest < ActiveSupport::TestCase
    setup do
      @account = connected_account
      @conversation = create_conversation!
      DmSetting.current.update!(
        ai_models: %w[groq:openai/gpt-oss-120b groq:openai/gpt-oss-20b groq:qwen/qwen3.8-27b],
        vision_models: %w[groq:qwen/qwen3.8-27b]
      )
    end

    test "history shows both sides, but not failed replies or the messages being answered" do
      create_dm!(@conversation, :customer, "before the reset", at: 2.days.ago)
      create_dm!(@conversation, :customer, "do you have the blue dress?", at: 10.minutes.ago)
      create_dm!(@conversation, :assistant, "Would you like it?", at: 9.minutes.ago).update!(reaction: "❤️")
      create_dm!(@conversation, :assistant, "never arrived", at: 8.minutes.ago, status: "message_failed")
      create_dm!(@conversation, :human, "we have two sizes", at: 7.minutes.ago)
      latest = create_dm!(@conversation, :customer, "the second one")
      @conversation.update!(last_ai_processed_message_id: latest.id - 1)

      request, = compose

      history = request.dig(:messages, 1, :content)[/history:\n(.*?)\n\nnew messages:/m, 1]
      assert_equal <<~TEXT.strip, history
        customer: do you have the blue dress?
        you: Would you like it? (customer reacted ❤️)
        team member: we have two sizes
      TEXT
      assert_equal "openai/gpt-oss-120b", request[:model]
      assert_equal({ reasoning_effort: "low", max_tokens: 800 }, request.slice(:reasoning_effort, :max_tokens))
      assert_equal true, request.dig(:response_format, :json_schema, :strict)
    end

    test "uses the next model while one is rate-limited, and remembers it" do
      create_dm!(@conversation, :customer, "hello")
      limit = Faraday::TooManyRequestsError.new("daily limit", { status: 429, headers: { "retry-after" => "3600" } })

      requests, result = compose_all { |request| request[:model] == "openai/gpt-oss-120b" ? raise(limit) : reply }
      assert_equal %w[openai/gpt-oss-120b openai/gpt-oss-20b], requests.pluck(:model)
      assert_equal "openai/gpt-oss-20b", result.dig("llm_metadata", "model")
      assert_equal "low", requests.last[:reasoning_effort]

      requests, = compose_all { reply }
      assert_equal %w[openai/gpt-oss-20b], requests.pluck(:model)
    ensure
      Sidekiq.redis { |redis| redis.call("DEL", *DmSetting.current.ai_models.map { |model| Ai::ModelLimits::KEY_PREFIX + model }) }
    end

    test "a reply that broke the JSON schema is retried on the next model" do
      create_dm!(@conversation, :customer, "hello")
      broken = Faraday::BadRequestError.new("bad", { status: 400, body: { "error" => { "code" => "json_validate_failed" } }.to_s })
      other = Faraday::BadRequestError.new("bad", { status: 400, body: "context_length_exceeded" })

      requests, result = compose_all { |request| request[:model] == "openai/gpt-oss-120b" ? raise(broken) : reply }
      assert_equal %w[openai/gpt-oss-120b openai/gpt-oss-20b], requests.pluck(:model)
      assert_equal "openai/gpt-oss-20b", result.dig("llm_metadata", "model")

      assert_raises(Faraday::BadRequestError) { compose_all { raise other } }
    end

    test "the last model gets one more try after a broken reply" do
      create_dm!(@conversation, :customer, "hello")
      broken = Faraday::BadRequestError.new("bad", { status: 400, body: { "error" => { "code" => "json_validate_failed" } }.to_s })
      tries = 0

      requests, result = compose_all { |request| request[:model] != "qwen/qwen3.8-27b" || (tries += 1) == 1 ? raise(broken) : reply }
      assert_equal %w[openai/gpt-oss-120b openai/gpt-oss-20b qwen/qwen3.8-27b qwen/qwen3.8-27b], requests.pluck(:model)
      assert_equal "qwen/qwen3.8-27b", result.dig("llm_metadata", "model")

      requests = []
      assert_raises(Faraday::BadRequestError) { compose_all { |request| requests << request[:model]; raise broken } }
      assert_equal 4, requests.size
    end

    test "when every model is rate-limited, the last limit reaches the job" do
      create_dm!(@conversation, :customer, "hello")
      limit = Faraday::TooManyRequestsError.new("busy", { status: 429, headers: { "retry-after" => "5" } })

      assert_raises(Faraday::TooManyRequestsError) { compose_all { raise limit } }
    ensure
      Sidekiq.redis { |redis| redis.call("DEL", *DmSetting.current.ai_models.map { |model| Ai::ModelLimits::KEY_PREFIX + model }) }
    end

    test "a provider out of credit is skipped for the next one" do
      DmSetting.current.update!(ai_models: %w[deepinfra:openai/gpt-oss-120b groq:openai/gpt-oss-120b])
      create_dm!(@conversation, :customer, "hello")
      no_credit = Faraday::ClientError.new("no balance", { status: 402, body: "You need positive balance" })

      requests, result = compose_all(deepinfra: true) { |request, provider| provider == "deepinfra" ? raise(no_credit) : reply }

      assert_equal [ [ "deepinfra", "openai/gpt-oss-120b" ], [ "groq", "openai/gpt-oss-120b" ] ], requests.map { |request| request.values_at(:provider, :model) }
      assert_equal "groq", result.dig("llm_metadata", "provider")
      assert_not ModelLimits.available?("deepinfra:openai/gpt-oss-120b")
    ensure
      Sidekiq.redis { |redis| redis.call("DEL", ModelLimits::KEY_PREFIX + "deepinfra:openai/gpt-oss-120b") }
    end

    test "a reply that skipped the schema is retried on the next model" do
      DmSetting.current.update!(ai_models: %w[deepinfra:openai/gpt-oss-120b groq:openai/gpt-oss-120b])
      create_dm!(@conversation, :customer, "where is my order?")
      no_reply_text = { "choices" => [ { "message" => { "role" => "assistant", "content" => { "language" => "english" }.to_json } } ] }

      requests, result = compose_all(deepinfra: true) { |_request, provider| provider == "deepinfra" ? no_reply_text : reply }

      assert_equal %w[deepinfra groq], requests.pluck(:provider)
      assert_equal "Hello!", result["reply_text"]
      assert ModelLimits.available?("deepinfra:openai/gpt-oss-120b"), "one broken reply does not take the model out"
    end

    test "gives up on a slow model as soon as stop_if says so" do
      create_dm!(@conversation, :customer, "how much is this?")
      checks = 0
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      requests, result = compose_all(stop_if: -> { (checks += 1) == 2 }) { sleep(5); reply }

      assert_nil result
      assert_equal 1, requests.size
      assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 3
    end

    test "a model error still reaches the job when it runs in its own thread" do
      create_dm!(@conversation, :customer, "hello")

      assert_raises(Faraday::BadRequestError) do
        compose_all { raise Faraday::BadRequestError.new("bad request", { status: 400, body: "nope" }) }
      end
    end

    test "a request the provider rejects reaches the job" do
      create_dm!(@conversation, :customer, "hello")
      too_long = Faraday::UnprocessableEntityError.new("too long", { status: 422, body: "context_length_exceeded" })

      requests = []
      assert_raises(Faraday::UnprocessableEntityError) { compose_all { |request| requests << request[:model]; raise too_long } }
      assert_equal %w[openai/gpt-oss-120b], requests
    end

    test "photos are sent to the vision model and described" do
      photo!
      requests, result = compose_all do
        reply("image_description" => "Red leather handbag", "photo_item" => "Leather Tote", "photo_price" => "45.00", "photo_currency" => "gbp")
      end

      assert_equal 1, requests.size
      assert_equal "qwen/qwen3.8-27b", requests.first[:model]
      assert_equal "none", requests.first[:reasoning_effort]
      text, image = requests.first.dig(:messages, 1, :content)
      assert_includes text[:text], "photo_rules:"
      assert_equal "https://cdn.example/a.jpg", image.dig(:image_url, :url)
      assert_equal "Red leather handbag", result.dig("facts", "image_description")
      assert_equal [ "Leather Tote", "45.00", "GBP" ], result["facts"].values_at("photo_item", "photo_price", "photo_currency")
    end

    test "a photo's prompt ends with the language to reply in" do
      create_dm!(@conversation, :customer, "یہ مل جائے گا؟", payload: {
        "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => "https://cdn.example/a.jpg" } } ] }
      })
      requests, = compose_all { reply({}) }

      text = requests.first.dig(:messages, 1, :content).first[:text]
      assert text.end_with?(ReplyComposer::PHOTO_LANGUAGE["urdu"]), text.last(200)
    end

    test "still answers when the photo cannot be read" do
      photo!
      requests, result = compose_all do |request|
        raise Faraday::BadRequestError, "cannot fetch image" if request[:model].start_with?("qwen")

        reply("image_description" => "made up", "photo_price" => "45.00")
      end

      assert_equal %w[qwen/qwen3.8-27b openai/gpt-oss-120b], requests.pluck(:model)
      assert_not_includes requests.last.dig(:messages, 1, :content), "photo_rules:"
      assert_equal "Hello!", result["reply_text"]
      assert_nil result.dig("facts", "image_description")
      assert_nil result.dig("facts", "photo_price")
      assert_equal "openai/gpt-oss-120b", result.dig("llm_metadata", "model")
    end

    test "the photo description reaches the team's handoff summary" do
      photo!
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: @conversation).call
      facts = Ai::OutputValidator.neutral_facts("english").merge("photo_item" => "Handbag", "image_description" => "Red leather handbag")
      Leads::TurnItems.new(conversation: @conversation, batch: batch).record!(facts: facts, phone_given: false)

      summary = Handoffs::SummaryBuilder.new(conversation: @conversation, batch: batch).call

      assert_equal "Red leather handbag", summary["items"].sole["description"]
      mail = HandoffMailer.with(conversation: @conversation, summary: summary, recipient: "a@example.com").buyer_handoff
      assert_includes mail.text_part.body.to_s, "Red leather handbag"
      assert_includes mail.html_part.body.to_s, "Red leather handbag"
    end

    private

    def photo!
      create_dm!(@conversation, :customer, nil, payload: {
        "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => "https://cdn.example/a.jpg" } } ] }
      })
    end

    def compose
      requests, result = compose_all { reply }
      [ requests.first, result ]
    end

    # Stubs the HTTP clients below langchainrb, to check what would really be sent to each provider.
    def compose_all(deepinfra: false, stop_if: -> { false })
      requests = []
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: @conversation).call
      with_env("GROQ_API_KEY" => "test", "DEEPINFRA_API_KEY" => (deepinfra ? "test" : nil), "GROQ_MAX_TOKENS" => nil) do
        config = LlmFactory.build
        (config[:text_models] + config[:vision_models]).uniq(&:provider).each do |model|
          model.llm.client.define_singleton_method(:chat) do |parameters:|
            requests << parameters.merge(provider: model.provider)
            yield(parameters, model.provider)
          end
        end
        LlmFactory.stub(:build, config) do
          result = ReplyComposer.new(
            conversation: @conversation, batch: batch, state: InstagramConversation.new.chat_state,
            details: {}, business_context: [], stop_if: stop_if
          ).call
          [ requests, result ]
        end
      end
    end

    def reply(facts = {})
      body = { "reply_text" => "Hello!", "language" => "english" }.merge(facts)
      { "choices" => [ { "message" => { "role" => "assistant", "content" => body.to_json } } ] }
    end
  end
end
