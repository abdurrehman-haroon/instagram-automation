require "test_helper"

module Dms
  class OrderCheckTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup do
      @conversation = InstagramConversation.create!(instagram_contact: InstagramContact.create!(ig_scoped_user_id: "order-check-user"))
      @contact = @conversation.instagram_contact
      @contact.update!(phone_number: "+923000000000", city: "Lahore", address: "House 1, Street 2", language: "english")
      @lead = @conversation.open_lead!
      @lead.update!(stage: "contactable", confirmed_details: Lead::DETAILS.keys)
      @foundation = item!("Velvet Foundation", variant: "22N", quantity: 2)
      @bag = item!("Red Handbag", price: 85, currency: "GBP")
      @scarf = item!("Silk Scarf", variant: "blue")
      # Shown once, as after the last detail.
      @first = turn("here is everything", reply: "Thank you! Anything else?")
    end

    test "shows every item with its size and quantity, and where it goes, without prices or the AI's question" do
      assert_equal <<~TEXT.strip, @first.content.delete_suffix("\n\n#{ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER}")
        Thank you!

        Here is your order:

        1. Velvet Foundation
        Size/colour: 22N
        Quantity: 2

        2. Red Handbag
        Quantity: 1

        3. Silk Scarf
        Size/colour: blue
        Quantity: 1

        Deliver to: House 1, Street 2, Lahore
        WhatsApp: +923000000000

        Our team will confirm the price and delivery. Is everything correct?
      TEXT
      assert_equal "contactable", @lead.reload.stage
      assert_not @conversation.reload.handoff_active?
    end

    test "asks for the links still missing with the order, and a yes confirms it without them" do
      @bag.update!(source: "description", url: nil)
      reply = turn("ok and what about payment", reply: "By bank transfer.")
      assert_includes reply.content, "in your order correct"

      @scarf.update!(source: "screenshot", url: nil, quantity: 2)
      reply = turn("make it 2 scarves", reply: "Noted.")
      assert_match(/WhatsApp: \+923000000000\n\nPlease also send the UK link for item 2, 3, if you have it\.\n\nOur team/, reply.content)

      turn_without_ai("yes")
      assert @lead.reload.order_confirmed_at
      summary = Handoffs::SummaryBuilder.new(conversation: @conversation.reload).call
      assert_equal [ nil, true, true ], summary["items"].map { |item| item["needs_link"] }
    end

    test "a plain yes confirms the order without the AI" do
      reply = turn_without_ai("ji sab theek hai")

      assert_match(/order confirm ho gaya hai!.*• 2 × Velvet Foundation \(22N\)\n• Red Handbag\n• Silk Scarf \(blue\)/m, reply.content)
      assert_equal "ready", @lead.reload.stage
      assert @lead.order_confirmed_at && @lead.emailed_at
      assert @conversation.reload.handoff_active?
    end

    test "a thumbs up is a yes, and thanks alone is not" do
      assert_no_difference("InstagramMessage.outbound_scope.count") { turn_without_ai("thanks") }
      assert_nil @lead.reload.order_confirmed_at

      turn_without_ai("👍🏽")
      assert @lead.reload.order_confirmed_at
    end

    test "remove 2 takes off the second item they saw and shows the order again" do
      reply = turn_without_ai("remove 2")

      assert_equal %w[wants declined wants], statuses
      assert_match(/\AHere is your order:.*1\. Velvet Foundation.*2\. Silk Scarf/m, reply.content)
      assert_not_includes reply.content, "Red Handbag"
      assert_nil @lead.reload.order_confirmed_at

      # The scarf is number 3 for the AI, but 2 in the list they see now.
      turn_without_ai("2 hata dein")
      assert_equal %w[wants declined declined], statuses
    end

    test "a removal whose reply failed to send doesn't remove a second item when it is tried again, and the new order is shown" do
      inbound = create_dm!(@conversation.reload, :customer, "remove 2")
      graph = Object.new
      graph.define_singleton_method(:post_json) { |*, **| raise MetaGraph::Error, "down" }
      MetaGraph::Client.stub(:new, ->(**) { graph }) do
        assert_raises(MetaGraph::Error) { ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call }
      end

      dry_run { ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call }

      assert_equal %w[wants declined wants], statuses
      assert_match(/Here is your order:.*2\. Silk Scarf/m, last_reply.content)
    end

    test "no asks what to change, and never cancels the order" do
      reply = turn_without_ai("nahi")

      assert_equal "Koi baat nahi! Aap kya change karna chahte hain?", reply.content
      assert_equal %w[wants wants wants], statuses

      reply = turn("3 foundations, in 24W", facts: { "sizes" => [ { "item" => 1, "size" => "24W" } ], "quantities" => [ { "item" => 1, "quantity" => 3 } ] }, reply: "Noted: 24W.")
      assert_match(/\ANoted: 24W\.\n\nHere is your order:\n\n1\. Velvet Foundation\nSize\/colour: 24W\nQuantity: 3/, reply.content)
    end

    test "a yes with a change shows the order again instead of confirming it" do
      reply = turn("yes but not the scarf", facts: { "order_ok" => true, "declined_items" => [ 3 ] }, reply: "Removed the scarf.")

      assert_match(/\ARemoved the scarf\.\n\nHere is your order:/, reply.content)
      assert_nil @lead.reload.order_confirmed_at
    end

    test "a yes with a question is answered and confirmed" do
      reply = turn("yes, and do you deliver to Lahore?", facts: { "order_ok" => true }, reply: "Yes, we deliver to Lahore. Is that ok?")

      assert_match(/\AYes, we deliver to Lahore\.\n\nThank you, your order is confirmed!/m, reply.content)
      assert @lead.reload.order_confirmed_at
    end

    test "a change the AI mistakes for a question about an older order still changes this one" do
      reply = turn("wrong address, House 9, Street 4", facts: { "existing_order" => true, "address" => "House 9, Street 4" }, reply: "Noted.")

      assert_includes reply.content, "Deliver to: House 9, Street 4, Lahore"
      assert_not @conversation.reload.handoff_active?
    end

    test "a question gets its answer and a short reminder, at most twice" do
      replies = 3.times.map { |n| turn("question #{n}?", reply: "Answer #{n}.").content }

      assert_equal [ "Answer 0.\n\nIs everything in your order correct?", "Answer 1.\n\nIs everything in your order correct?", "Answer 2." ], replies
    end

    test "a yes to another question doesn't confirm the order" do
      reply = turn("how much is this? https://www.example.co.uk/hat", payload: { "external_product_links" => [ "https://www.example.co.uk/hat" ] },
        reply: "Would you like to add it?")
      assert_includes reply.content, "Would you like to add it?"
      assert_not_includes reply.content, "in your order correct"

      reply = turn("yes", facts: { "wants_items" => [ 4 ], "wants_to_buy" => "yes" }, reply: "Added.")

      assert_nil @lead.reload.order_confirmed_at
      assert_match(/\AAdded\.\n\nHere is your order:.*4\. Item from example\.co\.uk/m, reply.content)
    end

    test "I want both takes both items, even if the AI reports only one" do
      links = [ "https://www.example.co.uk/hat", "https://www.example.co.uk/belt" ]
      reply = turn("I want both #{links.join(" ")}", payload: { "external_product_links" => links }, facts: { "wants_items" => [ 5 ], "wants_to_buy" => "yes" })

      assert_equal %w[wants wants wants wants wants], statuses
      assert_includes reply.content, "5. Item from example.co.uk"
    end

    test "add this too adds the link even if the AI only says so, but a question or a no doesn't" do
      add = ->(text, path) { turn("#{text} https://www.example.co.uk/#{path}", payload: { "external_product_links" => [ "https://www.example.co.uk/#{path}" ] }, reply: "Okay.") }
      add.call("can you add this one?", "hat")
      add.call("don't add this", "belt")
      assert_equal %w[asked asked], statuses.last(2)

      assert_includes add.call("add this too please", "coat").content, "4. Item from example.co.uk"
      assert_equal "wants", statuses.last
    end

    test "a saved number they don't want used is left out of the order and the team's email" do
      connected_account
      reply = turn("don't use my number", facts: { "refused" => "phone" }, reply: "Okay.")
      assert_includes reply.content, "Deliver to: House 1, Street 2, Lahore"
      assert_not_includes reply.content, "WhatsApp"

      perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { turn_without_ai("yes") }
      email = ActionMailer::Base.deliveries.sole.text_part.body.to_s
      assert_includes email, "phone (refused)"
      assert_includes email, "- Phone: -"
    end

    test "with every item removed nothing is confirmed, and the bot asks what they'd like instead" do
      turn("remove them all", facts: { "declined_items" => [ 1, 2, 3 ] }, reply: "Removed.")

      assert_equal "Removed. #{ProcessAiTurn::LOOKING_FOR_QUESTION["english"]}", last_reply.content
      assert_nil @lead.reload.order_confirmed_at
      assert_not @conversation.reload.handoff_active?
    end

    test "with no answer the team gets the order marked as not confirmed, and a later yes still confirms it" do
      assert_enqueued_with(job: Instagram::UnconfirmedOrderJob, args: [ @lead.id, @first.id ])
      connected_account

      Instagram::UnconfirmedOrderJob.perform_now(@lead.id, @first.id - 1)
      assert_nil @lead.reload.emailed_at, "a newer reply has its own job"

      perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { 2.times { Instagram::UnconfirmedOrderJob.perform_now(@lead.id, @first.id) } }
      assert_includes ActionMailer::Base.deliveries.sole.text_part.body.to_s, "NOT confirmed by the customer"
      assert @lead.reload.awaiting_order_confirmation?
      assert_equal "ready", @lead.stage
      assert_not @conversation.reload.handoff_active?

      assert_match(/order is confirmed/, turn_without_ai("yes").content)
      assert_not @lead.reload.awaiting_order_confirmation?
    end

    test "tells a yes, a no and a position from everything else" do
      { "Yes!" => :yes, "yesss" => :yes, "ok" => :yes, "okk" => :yes, "all good" => :yes, "Haan ji theek hai" => :yes, "g sahi hai confirm kar dein" => :yes,
        "جی ہاں سب ٹھیک ہے" => :yes, "✅" => :yes, "yes please confirm" => :yes, "it's perfect, thank you" => :yes,
        "no" => :no, "Nahi." => :no, "نہیں" => :no, "galat hai" => :no,
        "remove 2" => 2, "please remove item 3" => 3, "remove no. 1 please" => 1, "3 hata dein" => 3, "2 remove kar do" => 2,
        "yes but not the bag" => nil, "ok?" => nil, "is it correct?" => nil, "yes 2 please" => nil, "remove 2 of the bags" => nil, "thanks" => nil,
        "no thanks" => nil, "not the bag" => nil, "remove the bag" => nil, "❤️" => nil, "hi" => nil, "the order" => nil, "" => nil
      }.each do |text, answer|
        message = InstagramMessage.new(content: text, payload: {})
        batch = Messaging::Batching::InboundBatchBuilder::Batch.new(messages: [ message ], shared_content: [], external_product_links: [], image_urls: [])
        answer.nil? ? assert_nil(OrderCheck.answer(batch), text) : assert_equal(answer, OrderCheck.answer(batch), text)
      end
    end

    test "a long order, also in Urdu, fits in one Instagram message" do
      items = 14.times.map { |n| CustomerItem.new(number: n + 1, name: "Embroidered long sleeve cotton dress number #{n}", variant: "Medium, dark navy blue", quantity: 2) }

      %w[english urdu].each do |language|
        text = OrderCheck.new(items: items, details: { "address" => @contact.address, "city" => @contact.city, "phone" => @contact.phone_number }, language: language).message
        assert_operator text.bytesize, :<=, OrderCheck::MAX_BYTES
        assert_includes text, OrderCheck.text(:question, language)
      end
    end

    private

    def item!(name, **attributes)
      @lead.customer_items.create!(instagram_contact: @contact, instagram_conversation: @conversation, number: @lead.next_item_number,
        **{ source: "link", url: "https://www.example.co.uk/#{name.parameterize}", name: name, status: "wants" }, **attributes)
    end

    def statuses
      @lead.customer_items.reload.map(&:status)
    end

    def last_reply
      @conversation.instagram_messages.outbound_scope.not_failed.order(:id).last
    end

    def turn(text, facts: {}, reply: "Sure!", payload: {})
      facts = Ai::OutputValidator.neutral_facts("english").merge(facts)
      answer(text, payload, -> { { "reply_text" => reply, "facts" => facts, "llm_metadata" => {} } })
    end

    def turn_without_ai(text)
      answer(text, {}, -> { raise "the AI was called" })
    end

    def answer(text, payload, ai)
      inbound = create_dm!(@conversation.reload, :customer, text, payload: payload)
      composer = Object.new
      composer.define_singleton_method(:call) { ai.call }
      dry_run do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) { ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call }
      end
      last_reply
    end

    def dry_run(&)
      with_env("INSTAGRAM_SEND_REPLIES" => "false", &)
    end
  end
end
