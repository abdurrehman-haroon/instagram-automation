require "test_helper"

module Ai
  class ReplyComposerTest < ActiveSupport::TestCase
    setup do
      connected_account
      @conversation = create_conversation!
    end

    test "tells the model what is already known and what just arrived" do
      @conversation.instagram_contact.update!(address: "House 1, Street 2")
      create_dm!(@conversation, :customer, "my number is 03000000000")
      create_dm!(@conversation, :customer, nil, payload: { "shared_content" => [ { "content_type" => "post", "title" => "Blue dress post" } ] })
      state = InstagramConversation.new.chat_state.merge("refused" => [ "city" ])

      prompt = composer(state: state, details: { "phone_number" => "+923000000000" }).send(:user_prompt)

      assert_includes prompt, "customer: number given, city missing, address given"
      assert_includes prompt, "refused: city"
      assert_includes prompt, "[shared an Instagram post: Blue dress post]"
      assert_not_includes prompt, "+923000000000\nrefused"
    end

    test "lists the lead's items by number, with price, kind and status, and the summary of older messages" do
      lead = @conversation.open_lead!
      lead.customer_items.create!(instagram_contact: @conversation.instagram_contact, instagram_conversation: @conversation, number: 1,
        source: "link", order_type: "custom", name: "Silk Scarf", url: "https://www.example.co.uk/scarf", price: 99, currency: "GBP", status: "wants")
      lead.customer_items.create!(instagram_contact: @conversation.instagram_contact, instagram_conversation: @conversation, number: 2,
        source: "our_post", order_type: "in_stock", media_id: "post-1", name: "Red leather bag", variant: "brown")
      @conversation.update!(summary: "Asked about delivery to Karachi.")
      create_dm!(@conversation, :customer, "how long will they take?")

      prompt = composer.send(:user_prompt)

      assert_includes prompt, "1. Silk Scarf (£99.00, custom order from a UK website, wants)"
      assert_includes prompt, "2. Red leather bag (in stock (our post), brown, asked)"
      assert_includes prompt, "3. (for an item in a photo or described in these messages, if there is one)"
      assert_includes prompt, "summary of older messages (may include past visits; details in it are not confirmed):\nAsked about delivery to Karachi."
    end

    test "a link sent with the question is listed as a new custom order" do
      create_dm!(@conversation, :customer, "how long will it take?", payload: { "external_product_links" => [ "https://www.example.co.uk/item" ] })

      assert_includes composer.send(:user_prompt), "1. https://www.example.co.uk/item (custom order from a UK website, new in these messages)"
    end

    test "tells the model which details are still needed, leaving refused and twice-asked ones to the team" do
      @conversation.instagram_contact.update!(city: "Lahore")
      @conversation.open_lead!.confirm_details!(%w[city])
      create_dm!(@conversation, :customer, "I want it")
      state = InstagramConversation.new.chat_state

      assert_includes composer(state: state).send(:user_prompt), "still_needed: phone, address"
      settled = state.merge("refused" => [ "phone" ], "ask_counts" => { "address" => 2 })
      assert_includes composer(state: settled).send(:user_prompt), "still_needed: none"
    end

    test "the history starts when the last visit ended" do
      create_dm!(@conversation, :customer, "my address is House 9, Street 4")
      @conversation.open_lead!.close!
      @conversation.update!(last_ai_processed_message_id: @conversation.instagram_messages.maximum(:id))
      travel 1.second
      create_dm!(@conversation, :customer, "I want this one")

      assert_not_includes composer.send(:user_prompt), "House 9"
    end

    test "details saved from a past visit are shown as unconfirmed, and confirming them comes first" do
      @conversation.instagram_contact.update!(city: "Lahore", address: "House 1, Street 2")
      create_dm!(@conversation, :customer, "I want it")
      state = InstagramConversation.new.chat_state

      prompt = composer(state: state).send(:user_prompt)
      assert_includes prompt, "Saved from a past visit, not confirmed: city, address"
      assert_includes prompt, "still_needed: confirm, phone"

      # Their values only once an item is wanted, so a price question isn't answered with the address.
      lead = @conversation.open_lead!
      lead.customer_items.create!(instagram_contact: @conversation.instagram_contact, instagram_conversation: @conversation,
        number: 1, source: "description", name: "red bag", status: "wants")
      assert_includes composer(state: state).send(:user_prompt), "Saved from a past visit, not confirmed: city Lahore; address House 1, Street 2"
      asked_twice = state.merge("ask_counts" => { "confirm" => 2 })
      assert_includes composer(state: asked_twice).send(:user_prompt), "still_needed: phone"
    end

    test "asks whether they want anything else once, before their details" do
      create_dm!(@conversation, :customer, "I want it")
      state = InstagramConversation.new.chat_state

      assert_includes composer(state: state).send(:user_prompt), "may_ask: phone yes, city yes, address yes, confirm yes, more_items yes"
      assert_includes composer(state: state.merge("ask_counts" => { "more_items" => 1 })).send(:user_prompt), "more_items no"
    end

    test "a photo with no words is answered in the chat's language" do
      create_dm!(@conversation, :customer, nil)
      state = InstagramConversation.new.chat_state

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
      state = InstagramConversation.new.chat_state.merge("ask_counts" => { "phone" => 2 })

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

    def composer(state: InstagramConversation.new.chat_state, details: {}, business_context: [])
      batch = Messaging::Batching::InboundBatchBuilder.new(conversation: @conversation).call
      model = LlmFactory::Model.new(name: "groq:test-model", provider: "groq", id: "test-model", llm: Object.new, chat_options: {})
      LlmFactory.stub(:build, { text_models: [ model ], vision_models: [] }) do
        ReplyComposer.new(conversation: @conversation, batch: batch, state: state, details: details, business_context: business_context)
      end
    end
  end
end
