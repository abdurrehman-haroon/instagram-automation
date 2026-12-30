require "test_helper"

module Dms
  class ProcessAiTurnTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper
    include ActionMailer::TestHelper

    EMAIL_JOBS = [ ActionMailer::MailDeliveryJob ].freeze

    test "appends disclaimer to the first AI reply only" do
      conversation = create_conversation!

      run_turn(conversation, "price?")
      first_reply = conversation.instagram_messages.where(role: "assistant").last.content
      assert_includes first_reply, "Sure!"
      assert_includes first_reply, ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER

      run_turn(conversation, "and delivery?")
      assert_equal "Sure!", conversation.instagram_messages.where(role: "assistant").last.content
    end

    test "saves the phone and city the customer just gave on the contact" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(city: "Lahore")

      run_turn(conversation, "03000000000 Karachi", facts: { "wants_to_buy" => "yes" })

      contact = conversation.instagram_contact.reload
      assert_equal "+923000000000", contact.phone_number
      assert_equal "Karachi", contact.city
    end

    test "says who added each detail, and the bot shows the order once the team filled in the rest" do
      conversation = create_conversation!
      contact = conversation.instagram_contact
      run_turn(conversation, "I want the red bag, I'm in Lahore", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "city" => "Lahore" })
      assert_equal "bot", contact.reload.detail_source(:city)

      contact.save_from_team(phone_number: "03000000000", address: "House 1, Street 2", city: "Lahore")
      assert_equal({ "city" => "bot", "phone_number" => "team", "address" => "team" }, contact.reload.details_by.slice("city", "phone_number", "address"))
      assert_equal "contactable", conversation.open_lead.stage

      run_turn(conversation, "ok", facts: { "wants_to_buy" => "yes" })
      assert_includes conversation.instagram_messages.where(role: "assistant").last.content, "House 1, Street 2"
      assert_not conversation.reload.handoff_active?

      run_turn(conversation, "03001111111", facts: {})
      assert_equal "bot", contact.reload.detail_source(:phone_number)
    end

    test "keeps the saved contact details when a message has none" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923009999999", city: "Lahore")

      run_turn(conversation, "what else do you sell?")

      contact = conversation.instagram_contact.reload
      assert_equal "+923009999999", contact.phone_number
      assert_equal "Lahore", contact.city
    end

    test "a wanted item opens an interested lead, and the team is not emailed yet" do
      conversation = create_conversation!

      perform_enqueued_jobs(only: EMAIL_JOBS) { run_turn(conversation, "I want the red bag", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes" }) }

      lead = conversation.reload.open_lead
      assert_equal "interested", lead.stage
      assert_equal [ [ 1, "red bag", "wants" ] ], lead.customer_items.map { |item| [ item.number, item.name, item.status ] }
      assert_not conversation.handoff_active?
      assert_empty ActionMailer::Base.deliveries
    end

    test "several items in one chat are kept side by side, and a number makes the lead contactable" do
      conversation = create_conversation!

      perform_enqueued_jobs(only: EMAIL_JOBS) do
        run_turn(conversation, "do you have red bags?", facts: { "new_items" => [ { "name" => "red bag" } ] })
        run_turn(conversation, "and black wallets?", facts: { "new_items" => [ { "name" => "black wallet" } ] })
        run_turn(conversation, "I'll take both", facts: { "wants_to_buy" => "yes", "wants_items" => [ 1, 2 ] })
        run_turn(conversation, "03000000000", facts: { "wants_to_buy" => "yes" })
      end

      lead = conversation.reload.open_lead
      assert_equal "contactable", lead.stage
      assert_equal %w[wants wants], lead.customer_items.map(&:status)
      assert_empty ActionMailer::Base.deliveries
    end

    test "with the item, number and city known, the bot asks for the address before handing over" do
      conversation = create_conversation!

      perform_enqueued_jobs(only: EMAIL_JOBS) do
        run_turn(conversation, "red bag please, Lahore, 03000000000", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "city" => "Lahore" })
      end
      assert_equal "needs_address", conversation.reload.stage
      assert_not conversation.handoff_active?

      perform_enqueued_jobs(only: EMAIL_JOBS) do
        run_turn(conversation, "House 1, Street 2, Model Town", facts: { "address" => "House 1, Street 2, Model Town", "asked" => "address" })
      end
      # Everything is known, but the team gets it only once the customer has said the order is right.
      assert_equal "contactable", conversation.reload.open_lead.stage
      assert_not conversation.handoff_active?
      perform_enqueued_jobs(only: EMAIL_JOBS) { run_turn(conversation, "yes") }
      confirmation = conversation.instagram_messages.where(role: "assistant").last.content
      assert_match(/\AThank you, your order is confirmed!.*\n• red bag\n.*contact you shortly/m, confirmation)

      perform_enqueued_jobs(only: EMAIL_JOBS) { run_turn(conversation, "thanks", facts: {}) }

      conversation.reload
      assert conversation.handoff_active?
      assert_equal "House 1, Street 2, Model Town", conversation.instagram_contact.address
      lead = conversation.open_lead
      assert_equal "ready", lead.stage
      assert lead.emailed_at
      assert_equal 1, ActionMailer::Base.deliveries.size
    end

    test "refusing the number and the address still hands over, with one email that says so" do
      conversation = create_conversation!

      perform_enqueued_jobs(only: EMAIL_JOBS) do
        run_turn(conversation, "I want the red bag", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes" })
        run_turn(conversation, "no, I won't share my number", facts: { "refused" => "phone" })
        assert_equal "needs_city", conversation.reload.stage
        run_turn(conversation, "Lahore", facts: { "city" => "Lahore" })
        assert_not conversation.reload.handoff_active?
        run_turn(conversation, "I don't want to give my address", facts: { "refused" => "address" })
        run_turn(conversation, "yes")
      end

      conversation.reload
      assert conversation.handoff_active?
      assert_equal "ready", conversation.open_lead.stage
      assert_includes conversation.instagram_messages.where(role: "assistant").last.content, "your order is confirmed"
      mail = ActionMailer::Base.deliveries.sole
      assert_includes mail.text_part.body.to_s, "phone (refused), address (refused)"
      assert_includes mail.text_part.body.to_s, "No number: reply to them in Instagram DMs."
    end

    test "links and posts sent while the team has the chat go on the lead, with no reply" do
      conversation = create_conversation!
      lead = conversation.open_lead!
      conversation.update!(handoff_active: true, handoff_at: Time.current)
      link = "https://www.example.co.uk/gloves"
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "also this #{link}",
        payload: { "external_product_links" => [ link ] })

      2.times do
        result = Ai::ReplyComposer.stub(:new, ->(**) { flunk "no AI call expected" }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
        assert_equal :suppressed, result.status
      end

      assert_equal [ [ 1, link, "link" ] ], lead.customer_items.reload.map { |item| [ item.number, item.url, item.source ] }
      assert_equal 0, conversation.instagram_messages.outbound_scope.count
    end

    test "remembers a refusal, and forgets it when the number arrives" do
      conversation = create_conversation!

      run_turn(conversation, "no, not my number", facts: { "refused" => "phone" })
      assert_equal [ "phone" ], conversation.reload.refused

      run_turn(conversation, "fine, 03000000000")
      assert_empty conversation.reload.refused
    end

    test "a reply the same as the last one is not sent again" do
      conversation = create_conversation!
      run_turn(conversation, "hello") # the first reply carries the disclaimer
      run_turn(conversation, "is it in stock?")
      result = run_turn(conversation, "is it in stock??")

      assert_equal :suppressed, result.status
      assert_equal 2, conversation.instagram_messages.outbound_scope.count
      assert_equal conversation.instagram_messages.inbound_scope.maximum(:id), conversation.reload.last_ai_processed_message_id
    end

    test "a message that arrives while the AI writes drops the draft, and both get one reply" do
      conversation = create_conversation!
      first = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "how much is this?")
      photo = nil
      seen = []
      composer = ->(batch:, **) do
        seen << batch.messages.map(&:id)
        # The photo comes in while the first draft is being written.
        photo ||= create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "a photo")
        Struct.new(:reply) { def call = { "reply_text" => reply, "facts" => {}, "llm_metadata" => {} } }.new("Draft #{seen.size}")
      end

      result = with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, composer) { ProcessAiTurn.new(inbound_message: first, account: connected_account).call }
      end

      assert_equal [ [ first.id ], [ first.id, photo.id ] ], seen
      assert_equal :processed, result.status
      assert_equal [ "Draft 2" ], conversation.instagram_messages.outbound_scope.pluck(:content).map { |text| text.split("\n\n").first }
      assert_equal photo.id, conversation.reload.last_ai_processed_message_id
      assert_nil conversation.ai_turn_claimed_until
    end

    test "the AI is stopped when the photo lands, and the photo and question get one reply" do
      conversation = create_conversation!
      question = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "how much is this?")
      photo = nil
      seen = []
      composer = ->(batch:, stop_if:, **) do
        seen << batch.messages.map(&:id)
        # The photo lands while the AI writes about the question alone, which stops it.
        photo ||= create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "a photo")
        answer = stop_if.call ? nil : { "reply_text" => "It looks lovely.", "facts" => {}, "llm_metadata" => {} }
        Struct.new(:answer) { def call = answer }.new(answer)
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, composer) { ProcessAiTurn.new(inbound_message: question, account: connected_account).call }
      end

      assert_equal [ [ question.id ], [ question.id, photo.id ] ], seen
      assert_equal [ "It looks lovely." ], conversation.instagram_messages.outbound_scope.pluck(:content).map { |text| text.split("\n\n").first }
    end

    test "a fast typer still gets an answer after three dropped drafts" do
      conversation = create_conversation!
      first = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "hello")
      calls = 0
      composer = ->(**) do
        calls += 1
        create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "and #{calls}") if calls <= 4
        Struct.new(:reply) { def call = { "reply_text" => reply, "facts" => {}, "llm_metadata" => {} } }.new("Reply #{calls}")
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, composer) { ProcessAiTurn.new(inbound_message: first, account: connected_account).call }
      end

      # Drafts 1-3 dropped, draft 4 sent although "and 4" came in, then "and 4" answered on its own.
      assert_equal 5, calls
      assert_equal 2, conversation.instagram_messages.outbound_scope.count
      assert_equal conversation.instagram_messages.inbound_scope.maximum(:id), conversation.reload.last_ai_processed_message_id
    end

    test "a conversation another worker is answering is left to it, until its claim runs out" do
      conversation = create_conversation!
      conversation.update!(ai_turn_claimed_until: 1.minute.from_now)
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "is it in stock?")

      result = Ai::ReplyComposer.stub(:new, ->(**) { flunk "no AI call expected" }) do
        ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
      end
      assert_equal :busy, result.status

      conversation.update!(ai_turn_claimed_until: 1.second.ago)
      assert_equal :processed, run_turn(conversation, "still there?").status
    end

    test "stays quiet after a thank you, without calling the AI" do
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "thank you 🙏")

      Ai::ReplyComposer.stub(:new, ->(**) { flunk "no AI call expected" }) do
        ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
      end

      assert_equal inbound.id, conversation.reload.last_ai_processed_message_id
      assert_empty conversation.instagram_messages.outbound_scope
    end

    test "a voice note is heard before the turn, so a spoken number makes the lead contactable" do
      conversation = create_conversation!
      audio = { "message" => { "attachments" => [ { "type" => "audio", "payload" => { "url" => "https://cdn.example.com/a.mp4" } } ] } }
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: nil, payload: audio)
      transcriber = Object.new
      transcriber.define_singleton_method(:call) { |message| message.update!(voice_transcript: "thanks, mera number 03000000000 hai") }
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "Sure!", "facts" => { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes" }, "llm_metadata" => {} }
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::VoiceTranscriber.stub(:new, -> { transcriber }) do
          Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
            ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
          end
        end
      end

      conversation.reload
      assert_equal "contactable", conversation.open_lead.stage
      assert_equal "+923000000000", conversation.instagram_contact.phone_number
      assert_equal 1, conversation.instagram_messages.outbound_scope.count
    end

    test "a city said in a voice note moves the lead on, the same as a typed one" do
      conversation = create_conversation!
      ready_but_for!(conversation, :city)
      audio = { "message" => { "attachments" => [ { "type" => "audio", "payload" => { "url" => "https://cdn.example.com/a.mp4" } } ] } }
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: nil, payload: audio)
      transcriber = Object.new
      transcriber.define_singleton_method(:call) { |message| message.update!(voice_transcript: "main Multan se hoon") }
      # The model reads the transcript; here it reports the city only if the transcript reached it.
      composer = ->(batch:, **) do
        heard = batch.messages.first.voice_transcript.to_s
        Struct.new(:call).new({ "reply_text" => "Shukriya!", "facts" => { "city" => heard.include?("Multan") ? "Multan" : nil }, "llm_metadata" => {} })
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::VoiceTranscriber.stub(:new, -> { transcriber }) do
          Ai::ReplyComposer.stub(:new, composer) do
            ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
          end
        end
      end

      conversation.reload
      assert_equal "Multan", conversation.instagram_contact.city
      assert_includes conversation.instagram_messages.outbound_scope.last.content, "Deliver to: House 1, Street 2, Multan"
    end

    test "passes the chat to the team at the hourly reply limit" do
      conversation = create_conversation!
      DmSetting.current.update!(ai_replies_per_hour: 1)
      create_message!(conversation: conversation, direction: "outbound", role: "assistant", content: "Hi!")
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "hello?")

      Ai::ReplyComposer.stub(:new, ->(**) { flunk "no AI call expected" }) do
        ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
      end

      assert conversation.reload.handoff_active?
    end

    test "a reply asking to confirm the saved details lists them exactly as saved" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(city: "Lahore", address: "House 1, Street 2")

      run_turn(conversation, "I want the red bag", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "asked" => "confirm" })

      reply = conversation.instagram_messages.outbound_scope.order(:id).last.content
      assert_includes reply, "City: Lahore\nAddress: House 1, Street 2"
    end

    test "a question about the saved details before any item is wanted is dropped" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(city: "Lahore", address: "House 1, Street 2")
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "price?")
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "The team will confirm the price. Should we use your saved details?", "facts" => { "asked" => "confirm", "language" => "english" }, "llm_metadata" => {} }
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      reply = conversation.instagram_messages.outbound_scope.order(:id).last.content
      assert_equal "The team will confirm the price. #{ProcessAiTurn::LOOKING_FOR_QUESTION["english"]}", reply.split("\n\n").first
      assert_nil conversation.reload.last_asked
      assert_empty conversation.ask_counts
    end

    test "asking for the number after a question, before any item is wanted, is dropped" do
      conversation = create_conversation!
      conversation.open_lead!.customer_items.create!(instagram_contact: conversation.instagram_contact, instagram_conversation: conversation,
        number: 1, source: "description", name: "red bag", status: "asked")
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "do you have this in blue?")
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "Thanks for asking! Could you share your WhatsApp number, please?",
          "facts" => { "asked" => "phone", "wants_to_buy" => "unclear", "language" => "english" }, "llm_metadata" => {} }
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      reply = conversation.instagram_messages.outbound_scope.order(:id).last.content
      assert_equal "Thanks for asking! Would you like to order it?", reply.split("\n\n").first
      assert_nil conversation.reload.last_asked
      assert_empty conversation.ask_counts
    end

    test "after a changed address, the other saved details are asked about instead of promising the team" do
      load Rails.root.join("db/seeds/dm_quick_replies.rb")
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923000000000", city: "Lahore", address: "House 1, Street 2")
      run_turn(conversation, "I want the red bag", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "asked" => "confirm" })
      inbound = create_message!(conversation: conversation.reload, direction: "inbound", role: "customer", content: "new address: House 9, Street 4")
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "Got it, address updated. Our team will reach out soon to confirm your order.",
          "facts" => { "address" => "House 9, Street 4", "language" => "english" }, "llm_metadata" => {} }
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      reply = conversation.instagram_messages.outbound_scope.order(:id).last
      assert_equal "Got it, address updated. Should we use your other details from last time?\nNumber: +923000000000\nCity: Lahore", reply.content
      assert_equal [ "Yes, same", "Change them" ], reply.payload["quick_replies"].pluck("title")
      assert_equal "confirm", conversation.reload.last_asked
      assert_not conversation.handoff_active?
    end

    test "a first reply that skips the saved details asks about them all" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(city: "Lahore", address: "House 1, Street 2")

      run_turn(conversation, "I want the red bag", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "language" => "english" })

      reply = conversation.instagram_messages.outbound_scope.order(:id).last.content
      assert_includes reply, "Sure! Should we use your details from last time?\nCity: Lahore\nAddress: House 1, Street 2"
    end

    test "keeping the saved city and address but refusing the number completes the order, even if the model misses the yes" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923000000000", city: "Lahore", address: "House 1, Street 2")
      run_turn(conversation, "I want the red bag", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "asked" => "confirm" })
      inbound = create_message!(conversation: conversation.reload, direction: "inbound", role: "customer",
        content: "city and address are same, but don't use my number")
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "Got it, we'll keep Lahore and your address. Could you share a WhatsApp number?",
          "facts" => { "use_saved_details" => false, "refused" => "phone", "asked" => "phone", "language" => "english" }, "llm_metadata" => {} }
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      lead = conversation.reload.leads.last
      assert_equal %w[city address], lead.confirmed_details
      assert_match(/\AGot it, we'll keep Lahore and your address.\n\nHere is your order:/, conversation.instagram_messages.outbound_scope.order(:id).last.content)
    end

    test "a question in the same reply for the address they just gave is dropped" do
      conversation = create_conversation!
      run_turn(conversation, "I want the red bag, 03000000000", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "asked" => "address" })
      inbound = create_message!(conversation: conversation.reload, direction: "inbound", role: "customer", content: "House 1 C DHA")
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "Thanks for the details! Could you please share the complete delivery address (e.g., street and landmark)?",
          "facts" => { "address" => "House 1 C DHA", "asked" => "address", "language" => "english" }, "llm_metadata" => {} }
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      conversation.reload
      assert_equal "Thanks for the details!", conversation.instagram_messages.outbound_scope.order(:id).last.content
      assert_equal "House 1 C DHA", conversation.instagram_contact.address
      assert_equal 1, conversation.ask_counts["address"]
    end

    test "a third question about the saved details is dropped, and the order is shown" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(phone_number: "+923000000000", city: "Lahore", address: "House 1, Street 2")
      run_turn(conversation, "I want the red bag", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "asked" => "confirm" })
      run_turn(conversation, "how long is delivery?", facts: { "asked" => "confirm" })
      inbound = create_message!(conversation: conversation.reload, direction: "inbound", role: "customer", content: "cash on delivery?")
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "You can pay by bank transfer (we'll share the details). Should we use your saved details for this order?",
          "facts" => { "asked" => "confirm", "language" => "english" }, "llm_metadata" => {} }
      end

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      assert_match(/\AYou can pay by bank transfer \(we'll share the details\).\n\nHere is your order:/,
        conversation.instagram_messages.outbound_scope.order(:id).last.content)
    end

    test "asking for the phone books one follow-up, and a refusal books none" do
      conversation = create_conversation!

      run_turn(conversation, "I want the red bag", facts: { "new_items" => [ { "name" => "red bag" } ], "wants_to_buy" => "yes", "asked" => "phone" })
      assert_enqueued_with(job: Instagram::FollowUpJob, args: [ conversation.id, conversation.instagram_messages.maximum(:id) ])
      assert_equal 1, conversation.reload.ask_counts["phone"]

      clear_enqueued_jobs
      run_turn(conversation, "no, not my number", facts: { "refused" => "phone" })
      assert_no_enqueued_jobs(only: Instagram::FollowUpJob)
    end

    test "a question about the other page's items gets its link, without the AI, and is no lead" do
      DmSetting.current.update!(other_page_username: "home.example")
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "price of this sofa?")

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { flunk "no AI call expected" }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      conversation.reload
      assert_includes conversation.instagram_messages.outbound_scope.last.content, "@home.example"
      assert_nil conversation.open_lead
      assert_no_enqueued_jobs(only: Instagram::FollowUpJob)
    end

    test "the AI can spot a question for the other page that no topic word caught" do
      DmSetting.current.update!(other_page_username: "home.example")
      conversation = create_conversation!

      run_turn(conversation, "ghar ke liye kuch lena hai", facts: { "other_page" => true, "language" => "roman_urdu", "wants_to_buy" => "yes" })

      conversation.reload
      assert_includes conversation.instagram_messages.outbound_scope.last.content, "Yeh item hamare home aur furniture page ka hai"
      assert_nil conversation.open_lead
    end

    test "without an other page username, furniture questions go to the AI as usual" do
      conversation = create_conversation!

      run_turn(conversation, "price of this sofa?")

      assert_equal "Sure!", conversation.reload.instagram_messages.outbound_scope.last.content.split("\n").first
    end

    test "a question about an order already placed gets a fixed reply and goes to the team" do
      conversation = create_conversation!

      perform_enqueued_jobs(only: EMAIL_JOBS) do
        run_turn(conversation, "mera order kab aayega?", facts: { "existing_order" => true, "language" => "roman_urdu", "asked" => "phone" })
      end

      conversation.reload
      assert conversation.handoff_active?
      assert conversation.asked_about_order_at
      assert_equal Dms::OrderStatusReply::REPLIES["roman_urdu"], conversation.instagram_messages.outbound_scope.last.content.split("\n\n").first
      assert_nil conversation.open_lead
      assert_no_enqueued_jobs(only: Instagram::FollowUpJob)
      assert_match "Existing customer asking about their order", ActionMailer::Base.deliveries.last.text_part.body.to_s
    end

    test "a bare update? is an order question, answered without the AI" do
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "update?")

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { flunk "the AI was asked" }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      conversation.reload
      assert conversation.handoff_active?
      assert_equal Dms::OrderStatusReply::REPLIES["english"], conversation.instagram_messages.outbound_scope.last.content.split("\n\n").first
    end

    test "questions about a parcel on its way are order questions, but not ones from someone still deciding" do
      [
        "I'm waiting for an update", "still waiting for my package since last week", "Have you shipped the bag?",
        "where is my order", "when will my order reach me?", "haven't received my order", "mera parcel kab aayega?"
      ].each { |text| assert Dms::OrderStatusReply.asked?(text), text }

      [
        "how long does delivery take?", "if I order today when will my parcel arrive?", "I want this", "waiting for your reply",
        "when will you have new items?", "can you ship to Lahore?", "ok"
      ].each { |text| assert_not Dms::OrderStatusReply.asked?(text), text }
    end

    test "with no item, a chat the team wrote in lately goes to the team instead of asking what they are looking for" do
      conversation = create_conversation!
      create_dm!(conversation, :human, "Yours arrives next week", at: 2.days.ago)

      run_turn(conversation, "great, go ahead", facts: { "asked" => "phone", "language" => "english" })

      conversation.reload
      assert conversation.handoff_active?
      assert_equal Dms::OrderStatusReply::REPLIES["english"], conversation.instagram_messages.outbound_scope.assistant_scope.last.content.split("\n\n").first
    end

    test "a question for a detail before any item asks what they are looking for, not whether to order it" do
      conversation = create_conversation!

      run_turn(conversation, "I want to buy some products", facts: { "asked" => "phone", "language" => "english" })

      reply = conversation.reload.instagram_messages.outbound_scope.last.content.split("\n\n").first
      assert_equal "Sure! #{ProcessAiTurn::LOOKING_FOR_QUESTION["english"]}", reply
    end

    test "asking what we sell gets the fixed browsing reply, with no lead" do
      conversation = create_conversation!

      run_turn(conversation, "what are your best sellers?", facts: { "topic" => "browsing", "language" => "english" },
        reply: "Our best sellers are denim jackets and wallets.")

      conversation.reload
      assert_equal Dms::TopicReply::REPLIES["browsing"]["english"], conversation.instagram_messages.outbound_scope.last.content.split("\n\n").first
      assert_nil conversation.open_lead
      assert_not conversation.handoff_active?
    end

    test "asking for pictures of an item goes to the team; with no item it gets the browsing reply" do
      conversation = create_conversation!
      run_turn(conversation, "I want images", facts: { "topic" => "pictures", "language" => "english" })
      assert_equal Dms::TopicReply::REPLIES["browsing"]["english"], conversation.reload.instagram_messages.outbound_scope.last.content.split("\n\n").first
      assert_not conversation.handoff_active?

      perform_enqueued_jobs(only: EMAIL_JOBS) do
        run_turn(conversation, "do you have the red bag? send pictures", facts: { "new_items" => [ { "name" => "red bag" } ], "topic" => "pictures", "language" => "english" })
      end

      conversation.reload
      assert_equal Dms::TopicReply::REPLIES["pictures"]["english"], conversation.instagram_messages.outbound_scope.last.content
      assert conversation.handoff_active?
      assert_match "asked for pictures", ActionMailer::Base.deliveries.last.text_part.body.to_s
    end

    test "an off-topic question is steered back to ordering" do
      conversation = create_conversation!

      run_turn(conversation, "what's 1-1?", facts: { "topic" => "off_topic", "language" => "english" }, reply: "1 minus 1 equals 0.")

      conversation.reload
      assert_equal Dms::TopicReply::REPLIES["off_topic"]["english"], conversation.instagram_messages.outbound_scope.last.content.split("\n\n").first
      assert_not conversation.handoff_active?
    end

    test "a frustrated customer goes to the team" do
      conversation = create_conversation!

      perform_enqueued_jobs(only: EMAIL_JOBS) do
        run_turn(conversation, "still the same useless answer", facts: { "topic" => "frustrated", "inappropriate" => true, "language" => "english" })
      end

      conversation.reload
      assert_equal Dms::TopicReply::REPLIES["frustrated"]["english"], conversation.instagram_messages.outbound_scope.last.content.split("\n\n").first
      assert conversation.handoff_active?
      assert_match "frustrated", ActionMailer::Base.deliveries.last.text_part.body.to_s
    end

    test "anger at the bot goes to the team even when the AI misses it, but a troll is not handed over" do
      conversation = create_conversation!
      run_turn(conversation, "do you have wallets?")
      run_turn(conversation, "still the same bullshit answer", facts: { "language" => "english" }, reply: "Sorry! What are you looking for?")

      assert conversation.reload.handoff_active?
      assert_equal Dms::TopicReply::REPLIES["frustrated"]["english"], conversation.instagram_messages.outbound_scope.last.content

      troll = create_conversation!("dm-turn-troll")
      run_turn(troll, "rude message", facts: { "inappropriate" => true }, reply: "Sorry, I can't help with that.")
      run_turn(troll, "wtf", facts: { "inappropriate" => true })
      assert_not troll.reload.handoff_active?
    end

    test "Roman Urdu the AI called Urdu is kept as Roman Urdu" do
      conversation = create_conversation!

      run_turn(conversation, "mera order kab aayega?", facts: { "existing_order" => true, "language" => "urdu" })

      assert_equal Dms::OrderStatusReply::REPLIES["roman_urdu"], conversation.reload.instagram_messages.outbound_scope.last.content.split("\n\n").first
    end

    test "the price reply replaces the AI's price sentences, but not one that gives the delivery time" do
      turn = ProcessAiTurn.allocate
      text = "Team aap ko iski final price bhej degi. Iski price £55 hai aur delivery 2 se 4 weeks. Kya aap order karna chahte hain?"

      assert_equal "Iski price £55 hai aur delivery 2 se 4 weeks. Kya aap order karna chahte hain?", turn.send(:without_price_talk, text)
    end

    test "a photo with no words keeps the language the chat was in" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(language: "roman_urdu")

      photo = { "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => "https://cdn.example.com/photo.jpg" } } ] } }
      run_turn(conversation, nil, facts: { "existing_order" => true, "language" => "urdu" }, payload: photo)

      assert_equal Dms::OrderStatusReply::REPLIES["roman_urdu"], conversation.reload.instagram_messages.outbound_scope.last.content.split("\n\n").first
    end

    test "an English message keeps English even when the AI says Roman Urdu" do
      conversation = create_conversation!

      run_turn(conversation, "Where is my order? I ordered last week.", facts: { "existing_order" => true, "language" => "roman_urdu" })

      assert_equal Dms::OrderStatusReply::REPLIES["english"], conversation.reload.instagram_messages.outbound_scope.last.content.split("\n\n").first
      assert_equal "english", conversation.chat_state["language"]
    end

    test "the AI gets the price from our own post, and may say it" do
      TestPostCaptions::CAPTIONS["own-1"] = "Zara city bag\nColor: Black\nPrice: Rs 11,500"
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "price?",
        payload: { "shared_content" => [ { "content_type" => "post", "media_id" => "own-1", "title" => "Zara city bag" } ] })
      given = nil
      composer = Object.new
      composer.define_singleton_method(:call) { { "reply_text" => "The price is Rs 11,500.", "facts" => {}, "llm_metadata" => {} } }

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**args) { given = args[:post_details]; composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      assert_equal [ "Zara city bag | Color: Black | Price: Rs 11,500" ], given
      assert_equal "The price is Rs 11,500.", conversation.instagram_messages.outbound_scope.last.content.split("\n\n").first
    ensure
      TestPostCaptions::CAPTIONS.clear
    end

    test "a UK link gets its price with VAT first, then the AI's reply, and the team keeps the price" do
      TestProductPages::PAGES["https://shop.example.co.uk/lipstick"] =
        %(<script type="application/ld+json">{"@type": "Product", "name": "Matte Lipstick", "offers": {"price": "34.00", "priceCurrency": "GBP"}}</script>)
      conversation = create_conversation!
      given = nil
      composer = Object.new
      composer.define_singleton_method(:call) { { "reply_text" => "Great! Our team will confirm the final price in rupees. Would you like to order it?", "facts" => { "language" => "english" }, "llm_metadata" => {} } }

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**args) { given = args[:link_prices]; composer }) do
          inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer",
            content: "how much is this? https://shop.example.co.uk/lipstick", payload: { "external_product_links" => [ "https://shop.example.co.uk/lipstick" ] })
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      assert_equal [ "Matte Lipstick" ], given.map { |price| price["name"] }
      reply = conversation.instagram_messages.outbound_scope.last.content
      assert reply.start_with?("Here are the prices on the website:\n• Matte Lipstick: £34.00 (£28.33 + £5.67 UK VAT)\n")
      assert_includes reply, "Our team will send you the final price in rupees, with shipping to Pakistan.\n\nGreat! Would you like to order it?"
      item = conversation.reload.open_lead.customer_items.sole
      assert_equal [ "Matte Lipstick", BigDecimal("34"), "GBP", "custom" ], [ item.name, item.price, item.currency, item.order_type ]
    ensure
      TestProductPages::PAGES.clear
    end

    test "a screenshot of a UK price is priced like a link, and a price in rupees is left alone" do
      conversation = create_conversation!

      run_turn(conversation, "how much?", facts: { "language" => "english", "photo_item" => "Leather Tote", "photo_price" => "£45", "photo_currency" => "GBP" })
      reply = conversation.instagram_messages.outbound_scope.last.content
      assert reply.start_with?("Here are the prices on the website:\n• Leather Tote: £45.00 (£37.50 + £7.50 UK VAT)\n")
      tote = conversation.reload.open_lead.customer_items.sole
      assert_equal [ "screenshot", BigDecimal("45") ], [ tote.source, tote.price ]

      run_turn(conversation, "and this?", facts: { "language" => "english", "photo_item" => "Wallet", "photo_price" => "37000", "photo_currency" => "PKR" })
      assert_equal "Sure!", conversation.instagram_messages.outbound_scope.last.content
      wallet = conversation.reload.open_lead.customer_items.find_by!(name: "Wallet")
      assert_equal [ BigDecimal("37000"), "PKR", "Rs 37,000" ], [ wallet.price, wallet.currency, wallet.price_text ]
    end

    test "a picture of a product gets a request for its UK link, in the customer's language" do
      photo = { "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => "https://cdn.example/a.jpg" } } ] } }
      reply_to = lambda do |facts, user:, text: "do you have this?", payload: photo, reply: nil|
        conversation = create_conversation!(user)
        run_turn(conversation, text, facts: { "language" => "english" }.merge(facts), payload: payload, reply: reply)
        conversation.instagram_messages.outbound_scope.last.content
      end
      request = UkLinkRequest::TEXTS

      assert_includes reply_to.({ "photo_product" => true }, user: "plain"), request["english"]
      assert_includes reply_to.({ "photo_item" => "Tote", "photo_price" => "45", "photo_currency" => "GBP" }, user: "screenshot"), request["english"]
      assert_includes reply_to.({ "photo_product" => true }, user: "roman", text: "yeh chahiye mujhe"), request["roman_urdu"]

      assert_includes reply_to.({ "photo_product" => nil }, user: "unread-wanted"), request["english"]

      assert_not_includes reply_to.({ "photo_product" => nil }, user: "unread", text: "hello"), request["english"]
      assert_not_includes reply_to.({ "photo_product" => false, "wants_to_buy" => "yes" }, user: "receipt"), request["english"]
      assert_not_includes reply_to.({ "photo_item" => "Wallet", "photo_price" => "3700", "photo_currency" => "PKR" }, user: "our-post"), request["english"]
      with_link = photo.merge("external_product_links" => [ "https://www.example.co.uk/tote" ])
      assert_not_includes reply_to.({ "photo_product" => true }, user: "with-link", payload: with_link), request["english"]
      assert_not_includes reply_to.({ "photo_product" => true }, user: "asked", reply: "Nice! Please send the UK link."), request["english"]
    end

    test "the screenshot we asked for, after a link with no price, gets no request for a link" do
      conversation = create_conversation!
      link = "https://www.blocked.example.co.uk/item"
      run_turn(conversation, "I want this #{link}", facts: { "language" => "english" }, payload: { "external_product_links" => [ link ] })
      run_turn(conversation, "here", facts: { "language" => "english", "photo_product" => true, "photo_item" => "Tote", "photo_price" => "45", "photo_currency" => "GBP" },
        payload: { "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => "https://cdn.example/a.jpg" } } ] } })

      assert_not_includes conversation.instagram_messages.outbound_scope.last.content, UkLinkRequest::TEXTS["english"]
      # A picture of another item is asked for its link as usual.
      run_turn(conversation, "and this", facts: { "language" => "english", "photo_product" => true },
        payload: { "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => "https://cdn.example/b.jpg" } } ] } })
      assert_includes conversation.instagram_messages.outbound_scope.last.content, UkLinkRequest::TEXTS["english"]
    end

    test "a picture in the turn that completes the order still gets the link request, before the order" do
      conversation = create_conversation!
      ready_but_for!(conversation, :city)
      conversation.open_lead.customer_items.sole.update!(name: "Scarf", price: 10, currency: "GBP")

      run_turn(conversation, "Karachi, and this too", facts: { "language" => "english", "city" => "Karachi", "photo_product" => true },
        payload: { "message" => { "attachments" => [ { "type" => "image", "payload" => { "url" => "https://cdn.example/a.jpg" } } ] } },
        reply: "Nice! Could you send the UK link?")

      reply = conversation.instagram_messages.outbound_scope.last.content
      assert_match(/#{Regexp.escape(UkLinkRequest::TEXTS["english"])}.*Here is your order/m, reply)
      assert_not_includes reply, "Could you send"
      assert conversation.reload.open_lead.order_shown_at
    end

    test "an item the AI forgot to report is read from the customer's words and saved" do
      TestDescribedItems::AI_ANSWERS << { "items" => [ { "name" => "Velvet foundation", "size" => "22N", "quantity" => 3 } ] }
      conversation = create_conversation!

      run_turn(conversation, "I need 3 Velvet foundations in 22N", facts: { "language" => "english", "wants_to_buy" => "yes" }, reply: "Could you send the UK link?")

      item = conversation.reload.open_lead.customer_items.sole
      assert_equal [ "Velvet foundation", "22N", 3, "wants" ], [ item.name, item.variant, item.quantity, item.status ]
      assert item.needs_link?
    ensure
      TestDescribedItems::AI_ANSWERS.clear
    end

    test "our own reel is an item in stock with its price, and another page's reel is not an item" do
      Rails.cache.clear
      TestOwnMedia::MEDIA.replace([ { "id" => "own-1", "permalink" => "https://www.instagram.com/reel/Ours1/" } ])
      reel = ->(code, caption) { { "shared_content" => [ { "content_type" => "reel", "media_id" => "video-#{code}", "title" => caption, "asset_url" => "https://www.instagram.com/reel/#{code}/" } ] } }

      ours = create_conversation!
      run_turn(ours, "price?", payload: reel.call("Ours1", "Red bag\nPrice Rs 8,500"))
      item = ours.reload.open_lead.customer_items.sole
      assert_equal [ "Red bag", "our_post", "in_stock", "Rs 8,500" ], [ item.name, item.source, item.order_type, item.price_text ]

      other = InstagramConversation.create!(instagram_contact: InstagramContact.create!(ig_scoped_user_id: "reel-customer"))
      run_turn(other, "price?", payload: reel.call("Other1", "Red bag\nPrice Rs 8,500"))
      assert_nil other.reload.open_lead
    ensure
      TestOwnMedia::MEDIA.clear
      Rails.cache.clear
    end

    test "a link whose price can't be read asks for a screenshot" do
      conversation = create_conversation!

      run_turn(conversation, "I want this https://www.blocked.example.co.uk/item", facts: { "language" => "english", "wants_to_buy" => "yes" },
        payload: { "external_product_links" => [ "https://www.blocked.example.co.uk/item" ] })

      reply = conversation.instagram_messages.outbound_scope.last.content
      assert reply.start_with?("I couldn't read the price on the blocked.example.co.uk link. Please send a screenshot that shows the price.\n\nSure!")
      assert_nil conversation.reload.open_lead.customer_items.sole.price
    end

    test "answers one abusive message, then stays quiet until a normal one" do
      conversation = create_conversation!

      run_turn(conversation, "rude message", facts: { "inappropriate" => true })
      run_turn(conversation, "another rude message", facts: { "inappropriate" => true })
      assert_equal 1, conversation.instagram_messages.outbound_scope.count

      run_turn(conversation, "sorry, do you sell bags?")
      assert_equal 2, conversation.instagram_messages.outbound_scope.count
      assert_not conversation.reload.inappropriate_quiet?
    end

    test "failed send keeps the failure on record and leaves the message for the next turn" do
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "price?")
      state_before = conversation.slice(*InstagramConversation::CHAT_STATE_COLUMNS)
      status_before = conversation.status

      error = assert_raises(MetaGraph::Error) { run_turn_with_failing_send(inbound) }

      assert_equal "token expired", error.message
      failed = conversation.instagram_messages.find_by!(direction: "outbound")
      assert_equal "message_failed", failed.status.slug
      assert_equal "token_error", failed.disposition.slug
      assert_includes failed.content, "Which item do you mean?"
      assert_equal inbound.platform_message_id, failed.in_reply_to_platform_message_id

      conversation.reload
      assert_equal state_before, conversation.reload.slice(*InstagramConversation::CHAT_STATE_COLUMNS)
      assert_equal status_before, conversation.status
      assert_nil conversation.last_ai_processed_message_id
    end

    test "a clear request for a person is answered in their language without the AI and goes to the team" do
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "kisi bande se baat karni hai")

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { flunk "no AI call expected" }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end

      conversation.reload
      assert conversation.handoff_active?
      assert conversation.awaiting_requested_person?
      assert_includes conversation.instagram_messages.outbound_scope.last.content, Dms::PersonRequest::REPLIES["roman_urdu"]
      assert_enqueued_emails 1
    end

    test "asking for a person in other words gets the same reply, and a word like support alone does not" do
      conversation = create_conversation!
      run_turn(conversation, "is there support for delivery to Quetta?")
      assert_not conversation.reload.handoff_active?

      run_turn(conversation, "can I chat with your staff?", facts: { "wants_human" => true, "language" => "english" })

      conversation.reload
      assert conversation.awaiting_requested_person?
      assert_equal Dms::PersonRequest::REPLIES["english"], conversation.instagram_messages.outbound_scope.last.content
    end

    test "a reply never uses a saved city the customer hasn't confirmed, unless they name it" do
      conversation = create_conversation!
      conversation.instagram_contact.update!(city: "Lahore")

      run_turn(conversation, "how do you deliver?", reply: "We deliver to Lahore by courier.")
      assert_equal "We deliver by courier.", conversation.instagram_messages.outbound_scope.order(:id).last.content.lines.first.strip

      run_turn(conversation, "do you deliver to Lahore?", reply: "We deliver to Lahore by courier.")
      assert_equal "We deliver to Lahore by courier.", conversation.instagram_messages.outbound_scope.order(:id).last.content.lines.first.strip
    end

    test "failed send keeps a handoff that the team was already emailed about" do
      conversation = create_conversation!
      ready_but_for!(conversation, nil)
      run_turn(conversation, "hello")
      inbound = create_message!(conversation: conversation.reload, direction: "inbound", role: "customer", content: "yes please")

      assert_raises(MetaGraph::Error) { run_turn_with_failing_send(inbound) }

      conversation.reload
      assert_enqueued_emails 1
      assert conversation.handoff_active?
      assert_equal "handoff_active", conversation.status.slug
      assert_equal "ready_for_human", conversation.stage
    end

    test "failed reply does not use up the first reply disclaimer" do
      conversation = create_conversation!
      inbound = create_message!(conversation: conversation, direction: "inbound", role: "customer", content: "price?")
      assert_raises(MetaGraph::Error) { run_turn_with_failing_send(inbound) }

      run_turn(conversation, "price please?")

      reply = conversation.instagram_messages.where(role: "assistant").order(:id).last
      assert_includes reply.content, ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER
    end

    private

    def run_turn_with_failing_send(inbound)
      composer = Object.new
      composer.define_singleton_method(:call) do
        { "reply_text" => "Which item do you mean?", "facts" => {}, "llm_metadata" => {} }
      end
      graph = Object.new
      graph.define_singleton_method(:post_json) { |*, **| raise MetaGraph::Error, "token expired" }

      Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
        MetaGraph::Client.stub(:new, ->(**) { graph }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end
    end

    # Runs a whole turn with the AI's answer given, and nothing sent to Instagram.
    def run_turn(conversation, text, facts: {}, payload: {}, reply: nil)
      inbound = create_message!(conversation: conversation.reload, direction: "inbound", role: "customer", content: text, payload: payload)
      composer = Object.new
      # A reply that asks for a detail names it.
      reply_text = reply || (facts["asked"] ? "Sure! What is your #{facts["asked"]}?" : "Sure!")
      composer.define_singleton_method(:call) { { "reply_text" => reply_text, "facts" => facts, "llm_metadata" => {} } }

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        Ai::ReplyComposer.stub(:new, ->(**) { composer }) do
          ProcessAiTurn.new(inbound_message: inbound, account: connected_account).call
        end
      end
    end

    # A wanted item and every detail except the one named, if any.
    def ready_but_for!(conversation, missing)
      details = { phone_number: "+923000000000", city: "Karachi", address: "House 1, Street 2" }.except(missing == :phone ? :phone_number : missing)
      conversation.instagram_contact.update!(details)
      lead = conversation.open_lead!
      lead.customer_items.create!(instagram_contact: conversation.instagram_contact, instagram_conversation: conversation, number: 1,
        source: "link", order_type: "custom", url: "https://www.example.co.uk/item", status: "wants")
      # Given in this visit, so nothing needs confirming.
      lead.update!(stage: "contactable", confirmed_details: Lead::DETAILS.keys - [ missing.to_s ])
    end

    def create_conversation!(user_id = "dm-turn-user")
      contact = InstagramContact.create!(ig_scoped_user_id: user_id)
      status = InstagramConversation.status_by_slug!("active")
      InstagramConversation.create!(
        instagram_contact: contact,
        status: status,
        disposition: status.dispositions.active.find_by(slug: "general")
      )
    end

    def create_message!(conversation:, direction:, role:, content:, payload: {})
      InstagramMessage.create!(
        instagram_contact: conversation.instagram_contact,
        instagram_conversation: conversation,
        direction: direction,
        role: role,
        platform_message_id: "mid-#{SecureRandom.hex(4)}",
        content: content,
        status: InstagramMessage.status_by_slug!(direction == "inbound" ? "message_received" : "message_sent"),
        received_at: direction == "inbound" ? Time.current : nil,
        sent_at: direction == "outbound" ? Time.current : nil,
        payload: payload
      )
    end
  end
end
