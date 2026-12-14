require "test_helper"

module Ai
  class ReplyComposerContextTest < ActiveSupport::TestCase
    setup do
      @account = connected_account
      @conversation = create_conversation!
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

      history = request.dig(:messages, 1, :content)[/recent_history:\n(.*?)\n\nreply_objective/m, 1]
      assert_equal <<~TEXT.strip, history
        customer: do you have the blue dress?
        you: Would you like it? (customer reacted ❤️)
        team member: we have two sizes
      TEXT
      assert_equal "openai/gpt-oss-120b", request[:model]
      assert_equal({ reasoning_effort: "low", max_tokens: 2000 }, request.slice(:reasoning_effort, :max_tokens))
    end

    test "photos are sent to the vision model and described" do
      photo!
      requests, result = compose_all { reply("image_description" => "Red leather handbag") }

      assert_equal 1, requests.size
      assert_equal "qwen/qwen3.8-27b", requests.first[:model]
      assert_equal "none", requests.first[:reasoning_effort]
      text, image = requests.first.dig(:messages, 1, :content)
      assert_includes text[:text], "photo_rules:"
      assert_equal "https://cdn.example/a.jpg", image.dig(:image_url, :url)
      assert_equal "Red leather handbag", result.dig("extracted_facts", "image_description")
    end

    test "still answers when the photo cannot be read" do
      photo!
      requests, result = compose_all do |request|
        raise Faraday::BadRequestError, "cannot fetch image" if request[:model].start_with?("qwen")

        reply("image_description" => "made up")
      end

      assert_equal %w[qwen/qwen3.8-27b openai/gpt-oss-120b], requests.pluck(:model)
      assert_not_includes requests.last.dig(:messages, 1, :content), "photo_rules:"
      assert_equal "Hello!", result["reply_text"]
      assert_nil result.dig("extracted_facts", "image_description")
      assert_equal "openai/gpt-oss-120b", result.dig("llm_metadata", "model")
    end

    test "the photo description reaches the team's handoff summary" do
      photo!
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: @conversation).call
      state = Workflow::StateResolver.new(
        current_state: {}, batch: batch, latest_message: batch.latest_message,
        classification: Workflow::IntentClassifier.new(batch: batch).call
      ).apply(extracted_facts: { "image_description" => "Red leather handbag" })

      summary = Handoffs::SummaryBuilder.new(conversation: @conversation, batch: batch, conversation_state: state).call

      assert_equal "Red leather handbag", summary["photo_description"]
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

    # Stubs the HTTP client below langchainrb, to check what would really be sent to Groq.
    def compose_all
      requests = []
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: @conversation).call
      with_env("GROQ_API_KEY" => "test", "GROQ_MODEL" => nil, "GROQ_VISION_MODEL" => nil, "GROQ_MAX_TOKENS" => nil) do
        config = LlmFactory.build
        config[:llm].client.define_singleton_method(:chat) { |parameters:| requests << parameters.dup; yield(parameters) }
        LlmFactory.stub(:build, config) do
          result = ReplyComposer.new(
            account: @account, conversation: @conversation, batch: batch, state_summary: InstagramConversation.default_conversation_state,
            reply_objective: "request_product_reference", business_context: [], classification: { "signals" => {} }
          ).call
          [ requests, result ]
        end
      end
    end

    def reply(facts = {})
      body = {
        "reply_text" => "Hello!",
        "extracted_facts" => PromptProfile::DEFAULT_PROFILE.dig("output_example", "extracted_facts").merge(facts)
      }
      { "choices" => [ { "message" => { "role" => "assistant", "content" => body.to_json } } ] }
    end
  end
end
