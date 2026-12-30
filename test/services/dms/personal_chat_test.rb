require "test_helper"

module Dms
  class PersonalChatTest < ActiveSupport::TestCase
    setup do
      @account = connected_account
      @conversation = create_conversation!
      @contact = @conversation.instagram_contact
    end

    test "a personal message gets no reply, and the team is asked" do
      assert_no_difference -> { bot_replies.count } do
        assert_equal :suppressed, turn("kal ghar aa rahe ho?", "topic" => "personal").status
      end

      assert @contact.reload.maybe_personal?
      assert_nil @conversation.reload.open_lead
      assert_not @conversation.handoff_active?
    end

    test "once they ask about an item they are answered and count as a customer again" do
      turn("haha", "topic" => "personal")
      turn("can you get me a red scarf?", "topic" => "personal", "wants_to_buy" => "yes", "new_items" => [ { "name" => "red scarf" } ])

      assert_equal 1, bot_replies.count
      assert_not @contact.reload.maybe_personal?
      assert_equal 1, @conversation.reload.open_lead.customer_items.count
    end

    test "an item, an order, a link or a past lead always gets an answer" do
      [ { "existing_order" => true }, { "wants_human" => true }, { "photo_product" => true }, { "city" => "Lahore" } ].each do |facts|
        assert_not personal?("hello", facts.merge("topic" => "personal")), facts.inspect
      end
      assert_not personal?("hello", { "topic" => "personal" }, links: [ "https://www.example.co.uk/a" ])
      assert personal?("hello", { "topic" => "personal" })

      @conversation.open_lead!
      assert_not personal?("hello", { "topic" => "personal" })
    end

    test "after only sharing reels with someone, small talk is personal but a question isn't" do
      share_reel!
      @contact.update!(maybe_personal_at: Time.current)

      assert personal?("hahaha", { "topic" => "shop" })
      assert_not personal?("how much is delivery?", { "topic" => "shop" })
    end

    test "someone the team called a customer is never personal" do
      @contact.mark_customer!

      assert_not personal?("hello", { "topic" => "personal" })
    end

    test "a test chat is answered like a customer's" do
      @contact.mark_test!

      turn("kal ghar aa rahe ho?", "topic" => "personal")

      assert_equal 1, bot_replies.count
      assert @contact.reload.test?
    end

    test "the bot never calls the AI or writes in a chat marked personal" do
      @contact.mark_personal!
      message = create_dm!(@conversation, :customer, "price?")

      Ai::ReplyComposer.stub(:new, ->(**) { raise "the AI should not be asked" }) do
        assert_equal :suppressed, ProcessAiTurn.new(inbound_message: message, account: @account).call.status
      end
      assert_empty bot_replies
    end

    test "a chat marked personal while the AI writes gets no reply" do
      turn("hello", {}) { InstagramContact.find(@contact.id).mark_personal! }

      assert_empty bot_replies
    end

    test "marking personal ends a pause, and marking a customer leaves old messages unanswered" do
      @conversation.activate_handoff!
      @contact.reload.mark_personal!
      assert_not @conversation.reload.handoff_active?

      old = create_dm!(@conversation, :customer, "see you tomorrow")
      @contact.reload.mark_customer!
      assert_equal old.id, @conversation.reload.last_ai_processed_message_id
    end

    test "only reels from the team, and nothing else, looks like a friend" do
      share_reel!
      assert @conversation.reload.only_shared_by_team?

      create_dm!(@conversation, :customer, "haha")
      assert @conversation.reload.only_shared_by_team?

      create_dm!(@conversation, :human, "Your order was sent today")
      assert_not @conversation.reload.only_shared_by_team?
    end

    private

    def share_reel!
      create_dm!(@conversation, :human, nil).update!(message_type: "shared_post")
    end

    def bot_replies
      @conversation.instagram_messages.assistant_scope
    end

    def turn(text, facts, &while_writing)
      message = create_dm!(@conversation.reload, :customer, text)
      composer = Object.new
      composer.define_singleton_method(:call) do
        while_writing&.call
        { "reply_text" => "Sure!", "facts" => facts, "llm_metadata" => {} }
      end
      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) { ProcessAiTurn.new(inbound_message: message, account: @account).call }
      end
    end

    def personal?(text, facts, links: [])
      batch = Messaging::Batching::InboundBatchBuilder::Batch.new(messages: [ InstagramMessage.new(content: text, payload: {}) ],
        shared_content: [], external_product_links: links, image_urls: [])
      items = Leads::TurnItems.new(conversation: @conversation.reload, batch: Messaging::Batching::InboundBatchBuilder::Batch.new(messages: [], shared_content: [], external_product_links: [], image_urls: []))
      PersonalChat.new(conversation: @conversation, batch: batch, facts: facts, items: items, details: {}).call
    end
  end
end
