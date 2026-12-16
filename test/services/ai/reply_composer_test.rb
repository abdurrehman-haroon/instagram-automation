require "test_helper"

module Ai
  class ReplyComposerTest < ActiveSupport::TestCase
    setup do
      connected_account
      @conversation = create_conversation!
    end

    test "tells the model what is already known and what just arrived" do
      create_dm!(@conversation, :customer, "my number is 03000000000")
      create_dm!(@conversation, :customer, nil, payload: { "shared_content" => [ { "content_type" => "post", "title" => "Blue dress post" } ] })
      state = InstagramConversation.default_conversation_state.merge("refused" => [ "city" ])

      prompt = composer(state: state, details: { "phone_number" => "+923000000000" }).send(:user_prompt)

      assert_includes prompt, "phone: given"
      assert_includes prompt, "city: missing"
      assert_includes prompt, "refused: city"
      assert_includes prompt, "[shared an Instagram post: Blue dress post]"
      assert_not_includes prompt, "+923000000000\nproduct"
    end

    test "names a priced link, so the model knows which item it is" do
      create_dm!(@conversation, :customer, "can you order it?")
      link = "https://www.example.co.uk/scarf"
      state = InstagramConversation.default_conversation_state.merge(
        "product_reference_type" => "external_link", "product_reference_value" => link,
        "custom_order_prices" => [ { "link" => link, "name" => "Silk Scarf", "found" => true, "amount" => "99.00", "currency" => "GBP" } ]
      )

      assert_includes composer(state: state).send(:user_prompt), "product: Silk Scarf #{link}"
    end

    test "says whether the item is in stock or a custom order" do
      create_dm!(@conversation, :customer, "how long will it take?")
      state = InstagramConversation.default_conversation_state

      assert_includes composer(state: state.merge("product_reference_type" => "instagram_reference")).send(:user_prompt), "order_type: in-stock (our post)"
      assert_includes composer(state: state.merge("product_reference_type" => "external_link")).send(:user_prompt), "order_type: custom order from a UK website"
      screenshot = state.merge("product_reference_type" => "text_reference", "product_reference_metadata" => { "source" => "screenshot" })
      assert_includes composer(state: screenshot).send(:user_prompt), "order_type: custom order from a UK website"
      assert_includes composer(state: state.merge("product_reference_type" => "text_reference")).send(:user_prompt), "order_type: unknown"
    end

    test "an item sent with the question decides the order type before it is saved" do
      create_dm!(@conversation, :customer, "how long will it take?", payload: { "external_product_links" => [ "https://www.example.co.uk/item" ] })

      assert_includes composer.send(:user_prompt), "order_type: custom order from a UK website"
    end

    test "a photo with no words is answered in the chat's language" do
      create_dm!(@conversation, :customer, nil)
      state = InstagramConversation.default_conversation_state

      assert_includes composer(state: state.merge("language" => "roman_urdu")).send(:user_prompt), "reply_language: roman_urdu"
      assert_includes composer(state: state).send(:user_prompt), "reply_language: unknown"
    end

    test "the start of the prompt is the same for every customer, so it can be cached" do
      create_dm!(@conversation, :customer, "hello")
      notes = [ Knowledge::BusinessNotes::Note.new(source_kind: "faq", title: "Charges", content: "Answer: Rs 250") ]

      first = composer(business_context: notes).send(:system_prompt)
      create_dm!(@conversation, :customer, "another message")
      second = composer(business_context: notes, details: { "phone_number" => "+923000000000" }).send(:system_prompt)

      assert_equal first, second
      assert_includes first, "Answer: Rs 250"
    end

    test "stops asking for a detail after two asks or a refusal" do
      create_dm!(@conversation, :customer, "hello")
      state = InstagramConversation.default_conversation_state.merge("ask_counts" => { "phone" => 2 })

      assert_includes composer(state: state).send(:user_prompt), "may_ask: phone no, city yes"
      assert_includes composer(state: state.merge("refused" => [ "city" ], "ask_counts" => {})).send(:user_prompt), "may_ask: phone yes, city no"
    end

    test "says whether a link is from a UK website" do
      create_dm!(@conversation, :customer, "this one", payload: { "external_product_links" => [ "https://www.example.co.uk/item" ] })

      assert_includes composer.send(:user_prompt), "[sent a link from a UK website: https://www.example.co.uk/item]"
    end

    test "passes on what a voice note said, or that it could not be heard" do
      audio = { "message" => { "attachments" => [ { "type" => "audio", "payload" => { "url" => "https://cdn.example.com/a.mp4" } } ] } }
      heard = create_dm!(@conversation, :customer, nil, payload: audio)
      heard.update!(voice_transcript: "mujhe yeh bag chahiye")
      create_dm!(@conversation, :customer, nil, payload: audio)

      prompt = composer.send(:user_prompt)

      assert_includes prompt, "customer (voice note): mujhe yeh bag chahiye"
      assert_includes prompt, "[sent a voice note that could not be heard; ask them to type it]"
    end

    private

    def composer(state: InstagramConversation.default_conversation_state, details: {}, business_context: [])
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: @conversation).call
      model = LlmFactory::Model.new(name: "groq:test-model", provider: "groq", id: "test-model", llm: Object.new, chat_options: {})
      LlmFactory.stub(:build, { text_models: [ model ], vision_models: [] }) do
        ReplyComposer.new(conversation: @conversation, batch: batch, state: state, details: details, business_context: business_context)
      end
    end
  end
end
