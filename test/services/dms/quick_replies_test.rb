require "test_helper"

module Dms
  class QuickRepliesTest < ActiveSupport::TestCase
    setup do
      connected_account
      load Rails.root.join("db/seeds/dm_quick_replies.rb")
      @conversation = create_conversation!
    end

    test "a shared post gets the product buttons, in the customer's language" do
      reply = run_turn(@conversation, "dekhein", payload: shared_post, facts: { "language" => "roman_urdu" })

      titles = reply.payload["quick_replies"].pluck("title")
      assert_equal [ "Mujhe yeh chahiye", "Sawal poochna hai" ], titles
      assert reply.payload["quick_replies"].all? { |item| item["payload"].start_with?("btn:") }
    end

    test "no product buttons once the customer has said they want it, or when the reply asks something" do
      reply = run_turn(@conversation, "I want this", payload: shared_post, facts: { "wants_to_buy" => "yes", "asked" => "phone" })

      assert_nil reply.payload["quick_replies"]
    end

    test "a product shared while the reply asks for their number still gets the product buttons" do
      reply = run_turn(@conversation, "price?", payload: shared_post, facts: { "asked" => "phone" })

      assert_equal [ "I want this", "I have a question" ], reply.payload["quick_replies"].pluck("title")
    end

    test "the product buttons come before the cities until the customer wants the item" do
      reply = run_turn(@conversation, "price?", payload: shared_post, facts: { "asked" => "city" })

      assert_equal [ "I want this", "I have a question" ], reply.payload["quick_replies"].pluck("title")
    end

    test "a reply to a message is not a product" do
      reply = run_turn(@conversation, "ok", payload: { "shared_content" => [ { "content_type" => "reply", "media_id" => "m-1" } ] })

      assert_nil reply.payload["quick_replies"]
    end

    test "asking for the city shows the cities, and never after a refusal" do
      reply = run_turn(@conversation, "my number is 03000000000", facts: { "asked" => "city" })
      assert_includes reply.payload["quick_replies"].pluck("title"), "Lahore"

      @conversation.update!(refused: [ "city" ])
      reply = run_turn(@conversation, "ok", facts: { "asked" => "city" })
      assert_nil reply.payload["quick_replies"]
    end

    test "buttons can be switched off" do
      DmSetting.current.update!(quick_replies_enabled: false)

      reply = run_turn(@conversation, "dekhein", payload: shared_post)

      assert_nil reply.payload["quick_replies"]
    end

    test "tapping I want this makes a lead and asks for phone and city, without the AI" do
      run_turn(@conversation, "dekhein", payload: shared_post)
      button = DmQuickReply.find_by!(action: "wants_item")

      reply = tap!(@conversation, button)

      assert_equal Dms::QuickReplyAction::REPLIES.dig("english", "phone_and_city"), reply.content
      assert_equal "wants", @conversation.reload.open_lead.customer_items.sole.status
      assert_equal "interested", @conversation.open_lead.stage
      assert_equal 1, @conversation.ask_counts["phone"]
    end

    test "tapping a city saves it, then the address is asked for, and with it the lead is ready" do
      @conversation.instagram_contact.update!(phone_number: "+923000000000")
      lead = @conversation.open_lead!
      lead.confirm_details!(%w[phone])
      lead.customer_items.create!(instagram_contact: @conversation.instagram_contact, instagram_conversation: @conversation, number: 1,
        source: "description", name: "red bag", status: "wants")

      reply = tap!(@conversation, DmQuickReply.find_by!(value: "Lahore"))

      assert_equal "Lahore", @conversation.reload.instagram_contact.city
      assert reply.content.start_with?(Dms::QuickReplyAction::REPLIES.dig("english", "address"))
      assert_not @conversation.handoff_active?

      @conversation.instagram_contact.update!(address: "House 1, Street 2")
      lead.confirm_details!(%w[address])
      reply = tap!(@conversation, DmQuickReply.find_by!(value: "Karachi"))

      assert_equal "ready", lead.reload.stage
      assert @conversation.reload.handoff_active?
      assert_nil reply.payload["quick_replies"]
    end

    test "a deleted button, or an ask_ai one, goes to the AI as typed text" do
      other = DmQuickReply.create!(moment: "ask_city", action: "ask_ai", position: 50, titles: { "english" => "Ask" })
      assert_nil Dms::QuickReplyAction.button_for(batch_with_tap(other))

      other.destroy!
      assert_nil DmQuickReply.from_payload("btn:#{other.id}")
      assert_nil DmQuickReply.from_payload("Lahore")
    end

    test "Other city asks them to type it, with no buttons and no AI" do
      reply = tap!(@conversation, DmQuickReply.find_by!(action: "type_city"))

      assert reply.content.start_with?(Dms::QuickReplyAction::REPLIES.dig("english", "type_city"))
      assert_nil reply.payload["quick_replies"]
      assert_equal "city", @conversation.reload.last_asked
    end

    test "asking for the number and city together shows the city buttons" do
      run_turn(@conversation, "dekhein", payload: shared_post)
      reply = tap!(@conversation, DmQuickReply.find_by!(action: "wants_item"))

      assert_equal Dms::QuickReplyAction::REPLIES.dig("english", "phone_and_city"), reply.content
      assert_includes reply.payload["quick_replies"].pluck("title"), "Lahore"

      reply = run_turn(@conversation, "ok", facts: { "asked" => "phone" })
      assert_nil reply.payload["quick_replies"], "a reply that asks only for the number"
    end

    test "a returning customer is asked to confirm saved details, and Yes, same uses them" do
      @conversation.instagram_contact.update!(phone_number: "+923000000000", city: "Lahore", address: "House 1, Street 2")
      run_turn(@conversation, "dekhein", payload: shared_post)

      reply = tap!(@conversation, DmQuickReply.find_by!(action: "wants_item"))

      assert reply.content.start_with?(Dms::QuickReplyAction::REPLIES.dig("english", "confirm"))
      assert_includes reply.content, "\nCity: Lahore"
      assert_includes reply.content, "Address: House 1, Street 2"
      assert_equal [ "Yes, same", "Change them" ], reply.payload["quick_replies"].pluck("title")
      lead = @conversation.reload.open_lead
      assert_equal "contactable", lead.stage, "not ready on saved details alone"
      assert_not @conversation.handoff_active?

      tap!(@conversation, DmQuickReply.find_by!(action: "use_saved"))

      assert_equal %w[phone city address], lead.reload.confirmed_details
      assert_equal "ready", lead.stage
      assert @conversation.reload.handoff_active?
    end

    test "Change them asks for the new details and keeps the saved ones unconfirmed" do
      @conversation.instagram_contact.update!(city: "Lahore")
      lead = @conversation.open_lead!

      reply = tap!(@conversation, DmQuickReply.find_by!(action: "change_details"))

      assert reply.content.start_with?(Dms::QuickReplyAction::REPLIES.dig("english", "new_details"))
      assert_empty lead.reload.confirmed_details
    end

    test "a detail typed in this visit counts as confirmed" do
      @conversation.instagram_contact.update!(city: "Karachi")
      lead = @conversation.open_lead!

      run_turn(@conversation, "I moved to Lahore", facts: { "city" => "Lahore" })

      assert_equal "Lahore", @conversation.instagram_contact.reload.city
      assert_equal %w[city], lead.reload.confirmed_details
    end

    test "labels must fit Instagram's limit" do
      button = DmQuickReply.new(moment: "ask_city", action: "set_city", value: "X", titles: { "english" => "a" * 21 })

      assert_not button.valid?
      assert_not DmQuickReply.new(moment: "ask_city", action: "set_city", titles: { "english" => "X" }).valid?
    end

    private

    def shared_post
      { "shared_content" => [ { "content_type" => "post", "media_id" => "media-1", "title" => "Red bag" } ] }
    end

    # Runs a turn with the AI's answer given, and returns the reply recorded in dry run.
    def run_turn(conversation, text, payload: {}, facts: {})
      inbound = create_dm!(conversation.reload, :customer, text, payload: payload)
      composer = Object.new
      # A reply that asks for a detail names it.
      reply_text = facts["asked"] ? "Sure! What is your #{facts["asked"]}?" : "Sure!"
      composer.define_singleton_method(:call) { { "reply_text" => reply_text, "facts" => facts, "llm_metadata" => {} } }

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end
      conversation.instagram_messages.outbound_scope.order(:id).last
    end

    # A tap must never reach the AI.
    def tap!(conversation, button)
      inbound = create_dm!(conversation.reload, :customer, button.title_for("english"),
        payload: { "message" => { "text" => button.title_for("english"), "quick_reply" => { "payload" => "btn:#{button.id}" } } })

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { raise "the AI was called" }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end
      conversation.instagram_messages.outbound_scope.order(:id).last
    end

    def batch_with_tap(button)
      message = InstagramMessage.new(payload: { "message" => { "quick_reply" => { "payload" => "btn:#{button.id}" } } })
      Struct.new(:messages).new([ message ])
    end

    def create_conversation!
      contact = InstagramContact.create!(ig_scoped_user_id: "buttons-user")
      status = InstagramConversation.status_by_slug!("active")
      InstagramConversation.create!(instagram_contact: contact, status: status,
        disposition: status.dispositions.active.find_by(slug: "general"))
    end
  end
end
