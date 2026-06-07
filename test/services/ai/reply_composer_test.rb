require "test_helper"

module Ai
  class ReplyComposerTest < ActiveSupport::TestCase
    test "prompt includes saved instagram reference context" do
      account = connected_account
      conversation = create_conversation!
      message = InstagramMessage.create!(
        instagram_contact: conversation.instagram_contact,
        instagram_conversation: conversation,
        direction: "inbound",
        role: "customer",
        platform_message_id: "mid-reference",
        content: nil,
        status: InstagramMessage.status_by_slug!("message_received"),
        received_at: Time.current,
        payload: {
          "shared_content" => [
            {
              "content_type" => "post",
              "media_id" => "media-123",
              "title" => "Blue dress post",
              "asset_url" => "https://www.instagram.com/p/abc123/"
            }
          ]
        }
      )
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(
        messages: [ message ],
        shared_content: message.payload.fetch("shared_content"),
        external_product_links: [],
        assistant_input: "Inbound item 1:\nShared content type: post\nShared content title: Blue dress post\nShared content media id: media-123",
        last_message_id: message.id,
        latest_message: message,
        batch_cutoff: Time.current
      )

      composer = nil
      LlmFactory.stub(:build, { llm: Object.new, provider: "groq", model: "test-model", chat_options: {} }) do
        composer = ReplyComposer.new(
          account: account,
          conversation: conversation,
          batch: batch,
          state_summary: InstagramConversation.default_conversation_state,
          reply_objective: "collect_product_context",
          business_context: [],
          classification: {
            "primary_kind" => "product_intake",
            "product_reference_type" => "instagram_reference",
            "signals" => {
              "instagram_context_present" => true,
              "reference_clarity" => "usable"
            }
          }
        )
      end

      prompt = composer.send(:prompt_body)

      assert_includes prompt, "inbound_batch_context:"
      assert_includes prompt, "Shared content media id: media-123"
      assert_includes prompt, "Blue dress post"
      assert_includes prompt, "the Instagram reference in inbound_batch_context is already usable"
      assert_includes prompt, "\"media_id\": \"media-123\""
      assert_includes prompt, "Do not ask for size/variation unless clearly applicable"
      assert_includes prompt, "\"missing_details\": {\n    \"phone\": true,\n    \"city\": true\n  }"
      assert_not_includes prompt, "\"size\": true"
      assert_not_includes prompt, "\"variation\": true"
    end

    test "system prompt treats size and variation as optional product-specific details" do
      composer = nil
      LlmFactory.stub(:build, { llm: Object.new, provider: "groq", model: "test-model", chat_options: {} }) do
        composer = ReplyComposer.new(
          account: connected_account,
          conversation: create_conversation!,
          batch: Messaging::Batching::InboundBatchBuilder::Batch.new(
            messages: [],
            shared_content: [],
            external_product_links: [],
            assistant_input: "",
            last_message_id: nil,
            latest_message: nil,
            batch_cutoff: Time.current
          ),
          state_summary: InstagramConversation.default_conversation_state,
          reply_objective: "request_product_reference",
          business_context: [],
          classification: {
            "primary_kind" => "product_intake",
            "product_reference_type" => "none",
            "signals" => {}
          }
        )
      end

      instructions = composer.send(:prompt_instructions, validator: StubValidator.new)

      assert_includes instructions, "Size, colour, ML, quantity, model, and variation are optional product-specific details"
      assert_includes instructions, "If it is unclear whether size or variation applies, do not ask the customer for it"
    end

    test "acknowledge objective treats instagram story reply as usable reference" do
      account = connected_account
      conversation = create_conversation!
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(
        messages: [],
        shared_content: [
          {
            "content_type" => "reply",
            "title" => "Instagram story reply reference",
            "source_attachment_types" => [ "reply_to" ]
          }
        ],
        external_product_links: [],
        assistant_input: "Inbound item 1:\nCustomer text: i want this\nShared content type: reply\nShared content title: Instagram story reply reference",
        last_message_id: nil,
        latest_message: nil,
        batch_cutoff: Time.current
      )
      state = InstagramConversation.default_conversation_state.merge(
        "conversation_kind" => "product_intake",
        "product_reference_type" => "instagram_reference",
        "product_reference_value" => "Instagram story reply reference"
      )
      composer = nil
      LlmFactory.stub(:build, { llm: Object.new, provider: "groq", model: "test-model", chat_options: {} }) do
        composer = ReplyComposer.new(
          account: account,
          conversation: conversation,
          batch: batch,
          state_summary: state,
          reply_objective: "acknowledge_reference_wait_for_intent",
          business_context: [],
          classification: {
            "primary_kind" => "product_intake",
            "product_reference_type" => "instagram_reference",
            "signals" => {
              "instagram_context_present" => true,
              "reference_clarity" => "usable"
            }
          }
        )
      end

      prompt = composer.send(:prompt_body)

      assert_includes prompt, "treat it as usable"
      assert_includes prompt, "Do not ask what product they mean"
      assert_includes prompt, "Instagram story reply reference"
    end

    private

    StubValidator = Struct.new(:format_instructions, keyword_init: true)

    def create_conversation!
      contact = InstagramContact.create!(ig_scoped_user_id: "customer-#{SecureRandom.hex(4)}")
      status = InstagramConversation.status_by_slug!("active")
      InstagramConversation.create!(
        instagram_contact: contact,
        status: status,
        disposition: status.dispositions.active.find_by(slug: "general")
      )
    end
  end
end
