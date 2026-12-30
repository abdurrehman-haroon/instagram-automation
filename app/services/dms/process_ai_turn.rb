module Dms
  class ProcessAiTurn
    PRICE_TALK = /\bprices?\b|\bpriced\b|\bcosts?\b|\brupees?\b|£|\bqeemat\b|\bkeemat\b|قیمت/i
    # A sentence that also says how long delivery takes is kept: that part of the answer is not in the price reply.
    DELIVERY_TIME = /\b(?:days?|weeks?|din|hafte|hafton)\b|دن|ہفتے/i
    # How a reply asks about the details saved from a past visit.
    SAVED_DETAILS_WORDS = /\b(?:saved|last time|previous|pichli|pichhli|pehle wali)\b|پچھلی/i
    SAME_WORDS = /\b(?:same|yes|yeah|haan|han|ji|wahi|wohi|theek|thik|sahi)\b|وہی|ہاں|ٹھیک/i
    CHANGE_WORDS = /\b(?:different|change\w*|new|update\w*|badal\w*|naya|nayi|alag|not the same)\b|بدل|نیا|نئی|الگ/i
    # Words about confirming the order, which the order confirmation says itself.
    CONFIRM_WORDS = /\bconfirm\w*\b|کنفرم/i
    # How a reply promises that the team will be in touch.
    TEAM_PROMISE = /\b(?:team|reach out|contact you|get back|raabta)\b|ٹیم|رابطہ/i
    ORDER_QUESTION = {
      "english" => "Would you like to order it?",
      "roman_urdu" => "Kya aap isay order karna chahenge?",
      "urdu" => "کیا آپ اسے آرڈر کرنا چاہیں گے؟"
    }.freeze
    # The same, when no item is known yet: "order it" would make no sense.
    LOOKING_FOR_QUESTION = {
      "english" => "What are you looking for? Send a link or a post you like.",
      "roman_urdu" => "Aap kya dhoond rahe hain? Koi link ya post bhej dein jo aap ko pasand ho.",
      "urdu" => "آپ کیا ڈھونڈ رہے ہیں؟ کوئی لنک یا پوسٹ بھیج دیں جو آپ کو پسند ہو۔"
    }.freeze
    FIRST_AI_MESSAGE_DISCLAIMER = "#{Dms::Sender::BOT_NAME}: I’m automated and can make mistakes. Our team confirms final price, availability, and order details.".freeze

    # Newer messages restart the turn this many times; then a reply is sent so a fast typer still gets an answer.
    MAX_DROPPED_DRAFTS = 3
    MAX_ROUNDS = 8
    # Longer than any turn, so a worker that crashed doesn't keep the conversation for long.
    CLAIM_LENGTH = 3.minutes

    Result = Struct.new(:status, :last_message_id, keyword_init: true)
    # What a turn worked out before taking the lock, for save_and_send! to save and send.
    Draft = Struct.new(:batch, :state, :details, :items, :reply, :approved_text, :post_price, :prices, :not_a_lead, :personal, keyword_init: true) do
      def facts
        reply.fetch("facts")
      end
    end

    def initialize(inbound_message:, account: InstagramAccount.singleton)
      @inbound_message = inbound_message
      @conversation = inbound_message.instagram_conversation
      @account = account
    end

    # One worker answers a conversation at a time. A message's job that finds the conversation taken leaves its
    # message to that worker, which looks again for new messages before it sends and after it has sent.
    def call
      result = Result.new(status: :busy)
      dropped_drafts = 0

      MAX_ROUNDS.times do |round|
        break unless claim_conversation!

        begin
          result = answer_unanswered(may_drop_draft: dropped_drafts < MAX_DROPPED_DRAFTS, show_typing: round.zero?)
        ensure
          release_conversation!
        end
        dropped_drafts += 1 if result.status == :superseded
        break unless result.status == :superseded || newer_messages_than?(result.last_message_id)
      end

      result
    end

    private

    attr_reader :account, :conversation, :inbound_message

    # Everything slow (voice notes, link prices, the AI) runs without locking the conversation, so new messages
    # are saved meanwhile. The lock is taken only to check for them, save the new state and send.
    def answer_unanswered(may_drop_draft:, show_typing:)
      conversation.reload
      preflight = Workflow::Turns::Preflight.new(conversation: conversation, business_content: business_content).call
      return Result.new(status: preflight.status) if preflight.terminal?

      batch = preflight.batch
      Instagram::ShowTypingJob.perform_later(conversation.id) if show_typing && !conversation.instagram_contact.maybe_personal?
      transcriber = Ai::VoiceTranscriber.new
      batch.messages.each { |message| transcriber.call(message) }

      # A newer message makes this turn start again with it: the photo after "how much is this?", the question
      # after "hi". Asked again while the AI writes, so the AI is stopped as soon as one arrives.
      newer_arrived = -> { may_drop_draft && newer_messages_than?(batch.last_message_id) }
      return Result.new(status: :superseded, last_message_id: batch.last_message_id) if newer_arrived.call

      order_answer = answer_about_order(batch)
      if order_answer.nil? && batch.only_acknowledgement?
        mark_processed!(batch)
        return Result.new(status: :noop, last_message_id: batch.last_message_id)
      end

      state = conversation.chat_state
      other_page = Dms::OtherPageRedirect.new(batch: batch, state: state)
      # A tapped button, a question for the other page, a request for a person or "update?" needs no AI, so it is answered
      # even when the AI reply limit is reached.
      route = if Dms::QuickReplyAction.button_for(batch)
        :button
      elsif order_answer
        :order_answer
      elsif other_page.matches?
        :other_page
      elsif Dms::PersonRequest.asked?(customer_text(batch))
        :person
      elsif Dms::OrderStatusReply.asked?(customer_text(batch))
        :order_status
      else
        :ai
      end
      if route == :ai && reply_limit_reached?
        conversation.with_lock do
          mark_processed!(batch)
          Handoffs::Activate.call(conversation: conversation, account: account, reason: "reply_limit", batch: batch)
        end
        return Result.new(status: :suppressed, last_message_id: batch.last_message_id)
      end

      draft = write_reply(batch, state, route: route, other_page: other_page, order_answer: order_answer, stop_if: newer_arrived)
      return Result.new(status: :superseded, last_message_id: batch.last_message_id) if draft.nil?

      delivery_error = nil
      result = conversation.with_lock do
        save_and_send!(draft, may_drop_draft: may_drop_draft)
      rescue MetaGraph::Error => e
        # Raising inside the lock would roll back the failed message Sender just recorded, so it is raised after.
        delivery_error = e
        nil
      end
      raise delivery_error if delivery_error

      result
    end

    # What a turn has worked out before it takes the lock. Returns nil when a newer message stopped the AI.
    def write_reply(batch, state, route:, other_page:, order_answer:, stop_if:)
      details = Workflow::Contacts::DetailExtractor.new(inbound_batch: batch).call
      business_notes = Knowledge::BusinessNotes.new(business_content: business_content).call
      batch.shared_content = Instagram::SharedReels.new(account: account).call(batch.shared_content)
      post_details = route == :ai ? Instagram::OwnPostDetails.new(account: account).call(batch.shared_content) : []
      link_prices = route == :ai ? CustomOrders::LinkPrice.new.call(batch.external_product_links) : []
      items = Leads::TurnItems.new(conversation: conversation, batch: batch, link_prices: link_prices)

      reply = case route
      when :button
        Dms::QuickReplyAction.new(button: Dms::QuickReplyAction.button_for(batch), state: state, contact: conversation.instagram_contact,
          has_items: items.any?, lead: conversation.open_lead).call
      when :order_answer
        order_answer_reply(order_answer, language: Dms::MessageLanguage.guess(customer_text(batch)) || state["language"])
      when :other_page
        other_page.call
      when :person
        Dms::PersonRequest.new.call(language: Dms::MessageLanguage.guess(customer_text(batch)) || state["language"])
      when :order_status
        Dms::OrderStatusReply.new.call(language: Dms::MessageLanguage.guess(customer_text(batch)) || state["language"])
      else
        Ai::ReplyComposer.new(
          conversation: conversation, batch: batch, state: state, items: items, details: details,
          business_context: business_notes, post_details: post_details,
          link_prices: CustomOrders::PriceReply.covered(link_prices), order_check: order_check_for_ai, stop_if: stop_if
        ).call
      end
      return if reply.nil?

      add_forgotten_items!(reply["facts"], batch, items) if route == :ai

      # "Wrong address" about the order they were just shown is not about an older one, whatever the AI says.
      # Dms::OrderStatusReply still catches a clear "where is my order".
      reply["facts"]["existing_order"] = false if route == :ai && order_check_for_ai

      fix_language!(reply, batch, state)
      Workflow::FactsCheck.new(facts: reply["facts"] || {}, batch: batch, reply_text: reply["reply_text"]).call
      # Anger at the bot and picture requests are caught in code too, since the AI often misses them. Anger only after the
      # bot has replied, and not from someone whose last message was already abusive: that is a troll, who gets one
      # polite decline and then silence.
      if route == :ai
        facts = reply["facts"] ||= {}
        text = customer_text(batch)
        if Dms::TopicReply.frustrated?(text) && !state["inappropriate_quiet"] && bot_replied_before?
          facts["topic"] = "frustrated"
        elsif Dms::TopicReply.pictures_asked?(text) && !facts["topic"].in?(%w[frustrated personal])
          facts["topic"] = "pictures"
        end
      end
      personal = route == :ai && Dms::PersonalChat.new(conversation: conversation, batch: batch, facts: reply["facts"], items: items, details: details).call
      answer_missing_link!(reply, batch) if route == :ai
      reply = fixed_reply_for_facts(reply, other_page, route: route, has_item: items.any?)
      facts = reply.fetch("facts")

      Draft.new(
        batch: batch, state: state, details: details, items: items, reply: reply, personal: personal,
        approved_text: [ *business_notes.map(&:content), *post_details ].join("\n"),
        # Only a post with a price gives lines, so with none the reply can't say the post shows a price.
        post_price: post_details.any?,
        prices: link_prices + screenshot_prices(facts),
        # Fixed replies that are not about buying something new: no lead, buttons or follow-up.
        not_a_lead: (facts["other_page"] && other_page.enabled?) || facts["existing_order"] || facts["topic"].in?(Dms::TopicReply::NOT_A_LEAD)
      )
    end

    # What the AI learned is kept; only its words are replaced.
    def answer_missing_link!(reply, batch)
      missing = Dms::CantFindLink.new(batch: batch, conversation: conversation, faqs: business_content.faq_entries)
      return unless missing.matches?

      reply["reply_text"] = missing.reply_text(reply["facts"]["language"])
      reply["facts"]["asked"] = "none"
    end

    # They want something, but the AI reported no item: their own words are read once more.
    def add_forgotten_items!(facts, batch, items)
      return unless facts["wants_to_buy"] == "yes" && facts["new_items"].blank? && !facts["existing_order"]
      return if items.any? || batch.image_urls.present? || (facts["wants_items"].to_a & items.earlier.keys).any?

      facts["new_items"] = Ai::DescribedItems.new.call(customer_text(batch))
    end

    # The AI noticed something a fixed reply covers, in words the code didn't catch: send that fixed reply.
    def fixed_reply_for_facts(reply, other_page, route:, has_item:)
      facts = reply["facts"] || {}
      language = facts["language"]
      return other_page.call(language: language) if facts["other_page"] && route != :other_page && other_page.enabled?
      return reply if facts["other_page"]
      # An existing customer asking about their order: the team answers, never the AI.
      return Dms::OrderStatusReply.new.call(language: language) if facts["existing_order"]
      return Dms::PersonRequest.new.call(language: language) if facts["wants_human"]
      if Dms::TopicReply::REPLIES.key?(facts["topic"])
        return Dms::TopicReply.new.call(topic: facts["topic"], language: language, has_item: has_item || facts["new_items"].present?)
      end

      reply
    end

    # Under the conversation lock: saves what the turn learned, hands over if needed and sends the reply.
    def save_and_send!(draft, may_drop_draft:)
      batch = draft.batch
      facts = draft.facts
      if may_drop_draft && newer_messages_than?(batch.last_message_id)
        Rails.logger.info("process_ai_turn.draft_dropped conversation_id=#{conversation.id} last_message_id=#{batch.last_message_id}")
        return Result.new(status: :superseded, last_message_id: batch.last_message_id)
      end
      contact = conversation.instagram_contact
      # The team may have replied, or marked the chat as personal, while the AI was writing.
      return Result.new(status: :suppressed) if conversation.handoff_cooldown_active?(business_content: business_content) || contact.personal?

      # The bot stays quiet, and Home asks the team whether this is a friend.
      if draft.personal
        contact.update!(maybe_personal_at: Time.current)
        mark_processed!(batch)
        return Result.new(status: :suppressed, last_message_id: batch.last_message_id)
      end
      contact.update!(maybe_personal_at: nil) if contact.maybe_personal?

      had_order = wanted_items(conversation.open_lead).any?
      phone_given = draft.details["phone_number"].present?
      given = sync_contact_details!(details: draft.details, facts: facts)
      lead = draft.not_a_lead ? conversation.open_lead : draft.items.record!(facts: facts, phone_given: phone_given)
      # Asked twice already: the model sometimes asks a third time though may_ask says no. The question is dropped,
      # so the detail is settled and the team takes over.
      over_asked = asked_too_often?(facts["asked"], draft.state)
      facts["asked"] = "none" if over_asked
      # The model sometimes asks again, in the same reply, for the detail they just refused: that sentence is dropped.
      asked_refused = Workflow::FactsCheck::ASKED_WORDS.key?(facts["refused"])
      facts["asked"] = "none" if asked_refused && facts["asked"] == facts["refused"]
      # The model sometimes asks again, in the same reply, for a detail they just gave ("the complete address, with the
      # street"): that question is dropped. The team checks the details with them.
      asked_given = given.include?(facts["asked"]) && facts["asked"]
      facts["asked"] = "none" if asked_given
      # The model sometimes asks for the number or address, or to confirm the saved details, after a mere price or
      # payment question, before any item is wanted: that question is dropped. The city may be asked for a delivery question.
      early_ask = facts["asked"].in?(%w[phone address confirm]) && (lead.nil? || lead.customer_items.none?(&:wants?)) && facts["asked"]
      facts["asked"] = "none" if early_ask
      # With no item, that question would become "What are you looking for?". When the team wrote here lately, the customer
      # is most likely talking about an order the team knows, so the team gets the chat instead.
      team_knows_order = early_ask && !draft.items.any? && conversation.team_wrote_recently?
      facts["existing_order"] = true if team_knows_order
      # Details given in this visit count for it; saved ones only once they say "same as last time".
      if lead
        facts["use_saved_details"] = true if said_same?(draft)
        # "Same as last time" keeps every saved detail except one they refuse now.
        refused_now = [ *draft.state["refused"], facts["refused"] ].compact - [ "none" ]
        given += lead.unconfirmed_details(contact, refused_now) if facts["use_saved_details"]
        lead.confirm_details!(given)
      end
      # Saved details still unconfirmed for a wanted item, and the reply asks nothing: the model sometimes says the team
      # will be in touch here, though nothing has reached the team. Ask about the rest instead.
      confirm_rest = confirm_rest?(draft, lead: lead, contact: contact, facts: facts)
      facts["asked"] = "confirm" if confirm_rest
      new_state = Workflow::StateResolver.new(current_state: draft.state, details: draft.details, facts: facts, lead: lead, contact: contact).call
      lead_stage = lead&.stage_for(contact, phone_given: phone_given, settled: Workflow::StateResolver.settled(new_state))
      # Everything is known, but the customer hasn't said yet that the order is right. Only then is it ready for the team.
      order_pending = lead_stage == "ready" && lead.order_confirmed_at.nil?
      # Only the exact order they were shown can be confirmed.
      order_confirmed = order_pending && !draft.not_a_lead && facts["order_ok"] == true && shown_order(lead) == order_now(lead)
      if order_pending && !order_confirmed
        lead_stage = contact.phone_number.present? ? "contactable" : "interested"
        new_state["stage"] = "has_product_reference"
      end
      lead&.raise_stage!(lead_stage)
      before_turn = conversation.slice(*InstagramConversation::CHAT_STATE_COLUMNS, "status_id", "disposition_id")
      conversation.update!(new_state.slice(*InstagramConversation::CHAT_STATE_COLUMNS))
      conversation.update!(asked_about_order_at: Time.current) if facts["existing_order"]
      conversation.apply_workflow_status!
      route_to_human!(batch: batch, reason: Dms::PersonRequest::REASON) if facts["wants_human"]
      route_to_human!(batch: batch, reason: Dms::OrderStatusReply::REASON) if facts["existing_order"]
      topic_handoff = Dms::TopicReply::HANDOFF_REASONS[facts["topic"]]
      route_to_human!(batch: batch, reason: topic_handoff) if topic_handoff
      # The customer said the order is right: the team is emailed, and the customer is told it is confirmed.
      if order_confirmed
        route_to_human!(batch: batch, reason: "ready_for_human_followup")
        lead.update!(emailed_at: lead.emailed_at || Time.current, order_confirmed_at: Time.current)
      end

      # They were already answered politely once; another such message gets no reply.
      if facts["inappropriate"] && draft.state["inappropriate_quiet"]
        mark_processed!(batch)
        return Result.new(status: :suppressed, last_message_id: batch.last_message_id)
      end

      # Blank only when the customer's answer about the order needs no words before the list or the confirmation.
      reply_text = draft.reply["reply_text"].to_s
      if reply_text.present?
        reply_text = Workflow::ReplyGuardrails.new(
          reply_text: reply_text, approved_text: [ draft.approved_text, *known_prices(lead) ].join("\n"), post_price: draft.post_price,
          language: facts["language"],
          withheld: withheld_details(draft, facts: facts, lead: lead, contact: contact, state: new_state)
        ).call
      end
      reply_text = without_question_about(reply_text, detail: facts["refused"]) if asked_refused
      reply_text = without_question_about(reply_text, detail: asked_given) if asked_given
      reply_text = without_question_about(reply_text, detail: over_asked) if over_asked
      reply_text = ask_to_confirm_rest(reply_text, language: facts["language"], some_given: lead.confirmed_details.any?) if confirm_rest
      reply_text = early_ask ? without_early_ask(reply_text, asked: early_ask, language: facts["language"], has_item: draft.items.any?) : with_saved_details(reply_text, facts: facts, lead: lead, state: new_state, contact: contact)
      reply_text = Dms::OrderStatusReply.new.call(language: facts["language"])["reply_text"] if team_knows_order
      # The prices from their links go first, exactly as the websites show them.
      price_reply = draft.not_a_lead ? nil : CustomOrders::PriceReply.new(prices: draft.prices, language: facts["language"]).call
      if price_reply
        reply_text = [ price_reply, without_price_talk(reply_text) ].compact_blank.join("\n\n")
      end
      order_check = (order_check_to_send(draft, lead: lead) if order_pending && !order_confirmed)
      # The order check and the confirmation replace the AI's own questions, so whether it asks for the link is checked without them.
      if order_confirmed || order_check == "full"
        reply_text = answer_only(reply_text)
      elsif order_check
        reply_text = without_questions(reply_text)
      end
      # The order check asks for the missing links itself.
      asks_links = order_check == "full" && wanted_items(lead).any?(&:needs_link?)
      link_request = Dms::UkLinkRequest.new(facts: facts, batch: batch, items: draft.items).call(reply_text: reply_text) unless draft.not_a_lead || asks_links
      disclaimer = FIRST_AI_MESSAGE_DISCLAIMER unless bot_replied_before?
      if order_confirmed
        confirmation = Dms::OrderConfirmedReply.new.call(language: facts["language"], items: lead.customer_items.select(&:wants?))
        reply_text = [ reply_text, confirmation, link_request ].compact_blank.join("\n\n")
      else
        reply_text = [ reply_text, link_request ].compact_blank.join("\n\n")
        reply_text = with_order_check(reply_text, kind: order_check, lead: lead, language: facts["language"], after: disclaimer) if order_check
        reply_text = with_next_item_question(reply_text, language: facts["language"]) if reply_text.blank? || order_emptied?(lead, had_order: had_order, facts: facts)
      end
      reply_text = [ reply_text, disclaimer ].compact.join("\n\n")
      if repeat_of_last_reply?(reply_text)
        Rails.logger.info("process_ai_turn.repeat_not_sent conversation_id=#{conversation.id}")
        mark_processed!(batch)
        return Result.new(status: :suppressed, last_message_id: batch.last_message_id)
      end

      begin
        Dms::Sender.new(account: account, conversation: conversation).call(
          reply_text: reply_text,
          metadata: (draft.reply["llm_metadata"] || {}).merge("conversation_state" => new_state, Dms::OrderCheck::MARK => order_check,
            "order_shown" => (order_now(lead) if order_check == "full")).compact,
          quick_replies: draft.not_a_lead || order_check ? [] : Dms::QuickReplyPicker.new(conversation: conversation, batch: batch, state: new_state, lead: lead, reply_text: reply_text).call,
          reply_to_platform_message_id: batch.latest_message.platform_message_id
        )
      rescue MetaGraph::Error
        # The customer never saw this reply, so forget it was asked. Keep a handoff: the team has been emailed.
        conversation.update!(before_turn) unless conversation.handoff_active?
        raise
      end

      mark_processed!(batch)
      lead.update!(order_shown_at: Time.current) if order_check == "full" && lead.order_shown_at.nil?
      if order_pending && !order_confirmed
        book_unconfirmed_order!(lead)
      elsif !draft.not_a_lead
        book_follow_up!(state: new_state, lead: lead)
      end
      ActiveRecord.after_all_transactions_commit { Instagram::ChatSummaryJob.perform_later(conversation.id) }
      Result.new(status: :processed, last_message_id: batch.last_message_id)
    end

    # The order as an order check shows it: its items in that order, and a fingerprint of everything in it.
    def order_now(lead)
      items = wanted_items(lead)
      shown = items.map { |item| [ item.id, item.name, item.variant, item.quantity ] } + order_details.values_at(*Lead::DETAILS.keys)
      { "items" => items.map(&:id), "fingerprint" => Digest::SHA256.hexdigest(shown.to_json) }
    end

    # A saved number or address they don't want used isn't part of the order.
    def order_details
      contact = conversation.instagram_contact
      { "phone" => contact.phone_number, "city" => contact.city, "address" => contact.address }.except(*conversation.refused).compact_blank
    end

    def wanted_items(lead)
      lead ? lead.customer_items.reload.select(&:wants?) : []
    end

    # The bot's messages of this visit that showed the order or asked again whether it is right, oldest first.
    def order_checks(lead)
      replies = conversation.instagram_messages.outbound_scope.assistant_scope.not_failed
      replies.where("instagram_messages.created_at >= ?", lead.created_at).order(:id).last(20).map { |reply| reply.llm_metadata.to_h }
        .select { |metadata| metadata[Dms::OrderCheck::MARK].present? }
    end

    # The order in the last list the customer got. Kept on that message, so a change they haven't seen yet, such as one whose
    # reply failed to send, is never taken as confirmed.
    def shown_order(lead)
      order_checks(lead).filter_map { |metadata| metadata["order_shown"] }.last
    end

    # A plain yes, no or "remove 2", but only right after the bot asked whether the order is right: a yes to anything else
    # must not confirm an order. An item to remove comes back as that item.
    def answer_about_order(batch)
      lead = conversation.open_lead
      return if lead.nil? || lead.order_confirmed_at

      last_reply = conversation.instagram_messages.outbound_scope.not_failed.order(:id).last
      return if last_reply.nil? || last_reply.llm_metadata.to_h[Dms::OrderCheck::MARK].blank?

      answer = Dms::OrderCheck.answer(batch)
      return answer unless answer.is_a?(Integer)

      # The position in the list they saw, not in the list as it is now: a retried turn must not remove a second item.
      item_id = shown_order(lead)&.fetch("items")&.at(answer - 1) if answer.positive?
      lead.customer_items.find_by(id: item_id) if item_id
    end

    # The same shape as the AI's answer.
    def order_answer_reply(answer, language:)
      facts = Ai::OutputValidator.neutral_facts(language)
      facts["order_ok"] = answer == :yes
      facts["declined_items"] = [ answer.number ] if answer.is_a?(CustomerItem)
      text = answer == :no ? Dms::OrderCheck.text(:change, language) : ""
      { "reply_text" => text, "facts" => facts, "llm_metadata" => { "order_answer" => answer.is_a?(CustomerItem) ? "remove" : answer.to_s } }
    end

    # The positions the customer sees don't always match the item numbers the AI works with.
    def order_check_for_ai
      lead = conversation.open_lead
      shown = shown_order(lead) if lead && lead.order_confirmed_at.nil?
      return if shown.nil?

      numbers = lead.customer_items.where(id: shown["items"]).pluck(:id, :number).to_h
      positions = shown["items"].each_with_index.filter_map { |id, index| "#{index + 1} is item #{numbers[id]}" if numbers[id] }
      "shown, waiting for their yes. Positions in their list: #{positions.join(", ")}"
    end

    # The whole order the first time and after every change, then at most twice only the question. Nothing when they were
    # just asked what to change, or asked about another item: the reply's own question comes first.
    def order_check_to_send(draft, lead:)
      return if draft.not_a_lead || conversation.handoff_active? || draft.facts["inappropriate"]
      return if draft.reply.dig("llm_metadata", "order_answer") == "no"

      return "full" if shown_order(lead) != order_now(lead)

      asked_about = lead.customer_items.any? { |item| item.status == "asked" && draft.batch.message_ids.include?(item.first_message_id) }
      times_asked = order_checks(lead).count { |metadata| metadata[Dms::OrderCheck::MARK] == "again" }
      "again" if !asked_about && times_asked < Ai::ReplyComposer::MAX_ASKS
    end

    def with_order_check(reply_text, kind:, lead:, language:, after:)
      return [ reply_text, Dms::OrderCheck.text(:again, language) ].compact_blank.join("\n\n") if kind == "again"

      room = Dms::OrderCheck::MAX_BYTES - reply_text.bytesize - after.to_s.bytesize
      check = Dms::OrderCheck.new(items: wanted_items(lead), details: order_details, language: language).message(room: room)
      [ reply_text, check ].compact_blank.join("\n\n")
    end

    # They took the last item off the order, without saying they want nothing.
    def order_emptied?(lead, had_order:, facts:)
      had_order && wanted_items(lead).empty? && facts["refused"] != "purchase" && !conversation.handoff_active?
    end

    def with_next_item_question(reply_text, language:)
      return reply_text if reply_text.match?(/[?؟]/)

      [ reply_text, LOOKING_FOR_QUESTION.fetch(language.to_s, LOOKING_FOR_QUESTION["english"]) ].compact_blank.join(" ")
    end

    def book_unconfirmed_order!(lead)
      return if conversation.handoff_active? || lead.emailed_at

      reply_id = conversation.instagram_messages.outbound_scope.assistant_scope.not_failed.maximum(:id)
      ActiveRecord.after_all_transactions_commit do
        Instagram::UnconfirmedOrderJob.set(wait: Instagram::UnconfirmedOrderJob::WAIT).perform_later(lead.id, reply_id)
      end
    end

    # Saved details not confirmed in this visit, which the reply must not use: the model sometimes answers "delivery to
    # Lahore takes…" with a city from a past visit. The question about them may name them, and so may the customer.
    def withheld_details(draft, facts:, lead:, contact:, state:)
      return {} if facts["asked"] == "confirm"

      text = customer_text(draft.batch).downcase
      names = (lead || Lead.new).unconfirmed_details(contact, Workflow::StateResolver.settled(state))
      names.to_h { |name| [ name, contact[Lead::DETAILS.fetch(name)].to_s ] }.reject { |_name, value| text.include?(value.downcase) }
    end

    # A reply asking whether to use the saved details lists them, exactly as saved, unless it already shows them all.
    def with_saved_details(reply_text, facts:, lead:, state:, contact:)
      return reply_text unless facts["asked"] == "confirm"

      names = (lead || Lead.new).unconfirmed_details(contact, Workflow::StateResolver.settled(state))
      return reply_text if names.all? { |name| reply_text.include?(contact[Lead::DETAILS.fetch(name)].to_s) }

      [ reply_text, Dms::QuickReplyAction.saved_lines(contact: contact, names: names, language: facts["language"]) ].compact_blank.join("\n")
    end

    def confirm_rest?(draft, lead:, contact:, facts:)
      return false if lead.nil? || draft.not_a_lead || draft.reply.dig("llm_metadata", "quick_reply_action")
      return false unless facts["asked"].to_s.in?([ "", "none" ]) && !facts["use_saved_details"] && lead.customer_items.any?(&:wants?)

      state = draft.state
      return false if Array(state["refused"]).include?("confirm") || state.dig("ask_counts", "confirm").to_i >= Ai::ReplyComposer::MAX_ASKS

      lead.unconfirmed_details(contact, Workflow::StateResolver.settled(state)).any?
    end

    # Drops a promise that the team will be in touch, and asks about the saved details still unconfirmed.
    # Right after the question about the saved details, "same" or "yes" without asking to change one means use them.
    # The model sometimes misses it when they also refuse a detail ("same city and address, but not my number").
    def said_same?(draft)
      return false unless draft.state["last_asked"] == "confirm"

      text = customer_text(draft.batch)
      text.match?(SAME_WORDS) && !text.match?(CHANGE_WORDS)
    end

    # The detail the reply asks for, if it was already asked as often as allowed.
    def asked_too_often?(asked, state)
      return unless Workflow::StateResolver::COUNTED_ASKS.include?(asked) && asked != "more_items"

      asked if state.dig("ask_counts", asked).to_i >= Ai::ReplyComposer::MAX_ASKS
    end

    # Drops what the reply says about a detail they refused in these messages, such as asking for it after all.
    def without_question_about(reply_text, detail:)
      words = detail == "confirm" ? SAVED_DETAILS_WORDS : Workflow::FactsCheck::ASKED_WORDS.fetch(detail)
      kept = reply_text.split(/(?<=[.!?؟])\s+/).reject { |sentence| sentence.match?(words) }
      kept.join(" ").presence || reply_text
    end

    # "Your other details" once one was given in this visit, else the usual question.
    def ask_to_confirm_rest(reply_text, language:, some_given:)
      kept = reply_text.split(/(?<=[.!?؟])\s+/).reject { |sentence| sentence.match?(TEAM_PROMISE) }
      replies = Dms::QuickReplyAction::REPLIES
      texts = replies.fetch(language.to_s, replies["english"])
      question = some_given ? texts["confirm_rest"] : texts["confirm"].sub(/\A\S+!\s*/, "")
      [ *kept, question ].join(" ")
    end

    # Drops a question asked before any item is wanted: about the saved details, or one asking for a detail.
    # If no other question is left, asks whether they'd like to order it, or what they are looking for when no item is known.
    def without_early_ask(reply_text, asked:, language:, has_item:)
      detail_words = Regexp.union(Workflow::FactsCheck::ASKED_WORDS.fetch_values("phone", "address"))
      kept = reply_text.split(/(?<=[.!?؟])\s+/).reject do |sentence|
        asked == "confirm" ? sentence.match?(SAVED_DETAILS_WORDS) : sentence.match?(detail_words) && sentence.match?(/[?؟]\z/)
      end
      return kept.join(" ") if kept.any? { |sentence| sentence.match?(/[?؟]\z/) }

      questions = has_item ? ORDER_QUESTION : LOOKING_FOR_QUESTION
      [ *kept, questions.fetch(language.to_s, questions["english"]) ].join(" ")
    end

    def bot_replied_before?
      conversation.instagram_messages.outbound_scope.assistant_scope.not_failed.exists?
    end

    def business_content
      @business_content ||= account.business_content || InstagramAccountBusinessContent.new(instagram_account: account)
    end

    # The customer already has this exact text: sending it again only shows the bot is stuck.
    def repeat_of_last_reply?(reply_text)
      last_reply = conversation.instagram_messages.outbound_scope.assistant_scope.not_failed.recent_first.first
      last_reply.present? && last_reply.content.to_s.squish == reply_text.squish
    end

    # Only after asking for something, or once a product came up. The job checks again before sending.
    def book_follow_up!(state:, lead:)
      settings = DmSetting.current
      return unless settings.follow_up_enabled
      return if conversation.handoff_active? || state["refused"].any? || state["inappropriate_quiet"]

      minutes = if %w[phone city address].include?(state["last_asked"]) then settings.follow_up_after_ask_minutes
      elsif lead&.customer_items&.any? then settings.follow_up_after_product_minutes
      end
      return if minutes.nil?

      reply_id = conversation.instagram_messages.not_failed.maximum(:id)
      ActiveRecord.after_all_transactions_commit do
        Instagram::FollowUpJob.set(wait: minutes.minutes).perform_later(conversation.id, reply_id)
      end
    end

    # The customer's own words decide the language when they tell. Otherwise the AI's guess stays,
    # except that it sometimes calls Roman Urdu "urdu": urdu means Urdu script, and these words have none.
    def fix_language!(composer_result, batch, state)
      facts = composer_result["facts"] || {}
      text = customer_text(batch)
      # A photo or post with no words says nothing about the language, so the chat's language stays.
      if text.blank? && state["language"].present? && state["language"] != "unknown"
        facts["language"] = state["language"]
        return
      end
      language = Dms::MessageLanguage.guess(text)
      language ||= "roman_urdu" if facts["language"] == "urdu" && text.present?
      facts["language"] = language if language
    end

    # A screenshot of a UK product page, read by the vision model. Only pounds: a price in rupees is from
    # one of our own posts, and any other currency is not a UK shop.
    def screenshot_prices(facts)
      price = CustomOrders::LinkPrice.price(name: facts["photo_item"], amount: facts["photo_price"], currency: facts["photo_currency"], source: "screenshot")
      return [] unless price && price["currency"] == "GBP"

      [ price.merge("link" => nil, "found" => true) ]
    end

    # The price check covers prices, so the AI's own sentences about them would only repeat or contradict it.
    # Rupee prices come from our own posts or the team, so the bot may repeat them. A price in pounds is only what a
    # website asks, and CustomOrders::PriceReply is the one that tells it.
    def known_prices(lead)
      lead ? lead.customer_items.select { |item| item.currency == "PKR" }.filter_map(&:price_text) : []
    end

    def without_price_talk(reply_text)
      sentences = reply_text.split(/(?<=[.?!؟۔])\s+/)
      kept = sentences.reject { |sentence| sentence.match?(PRICE_TALK) && !sentence.match?(DELIVERY_TIME) }
      kept.join(" ")
    end

    def customer_text(batch)
      batch.messages.filter_map(&:customer_text).join(" ")
    end

    def mark_processed!(batch)
      conversation.update!(last_ai_processed_message_id: batch.last_message_id)
    end

    # Asked again and again while waiting, so it must skip the query cache jobs run with: a cached "no" would
    # never see the message arrive.
    def newer_messages_than?(message_id)
      return false if message_id.nil?

      InstagramMessage.uncached do
        conversation.instagram_messages.inbound_scope.customer_scope.where("instagram_messages.id > ?", message_id).exists?
      end
    end

    # An UPDATE that only succeeds when nobody holds the conversation, so two jobs can't both take it.
    def claim_conversation!
      InstagramConversation.where(id: conversation.id)
        .where("ai_turn_claimed_until IS NULL OR ai_turn_claimed_until < ?", Time.current)
        .update_all(ai_turn_claimed_until: CLAIM_LENGTH.from_now) == 1
    end

    def release_conversation!
      InstagramConversation.where(id: conversation.id).update_all(ai_turn_claimed_until: nil)
    end

    def reply_limit_reached?
      sent_last_hour = conversation.instagram_messages.outbound_scope.assistant_scope.not_failed
        .where("instagram_messages.created_at > ?", 1.hour.ago)
        .count
      sent_last_hour >= DmSetting.current.ai_replies_per_hour
    end

    # What the customer has just told us replaces what was saved: they may have moved, or be ordering for someone else.
    # Returns the details they gave, as Lead::DETAILS names.
    def sync_contact_details!(details:, facts:)
      contact = conversation.instagram_contact
      new_values = {
        phone_number: details["phone_number"].presence,
        city: details["city_value"].presence || facts["city"].presence,
        address: facts["address"].presence,
        language: facts["language"].presence_in(InstagramContact::LANGUAGES)
      }
      changes = {}
      new_values.each do |field, value|
        changes[field] = value if value && contact[field] != value
      end
      if changes.any?
        changes[:details_updated_at] = Time.current if changes.except(:language).any?
        contact.update!(changes)
      end
      Lead::DETAILS.select { |_name, field| new_values[field].present? }.keys
    end

    # Keeps the answer to anything they asked, without the bot's questions, which nobody would read once the team takes
    # over, and without its own words about the team, which the confirmation repeats.
    def answer_only(text)
      text.to_s.split(/(?<=[.!?؟۔])\s+/).reject do |sentence|
        sentence.strip.end_with?("?", "؟") || sentence.match?(TEAM_PROMISE) || sentence.match?(CONFIRM_WORDS)
      end.join(" ")
    end

    def without_questions(text)
      text.to_s.split(/(?<=[.!?؟۔])\s+/).reject { |sentence| sentence.strip.end_with?("?", "؟") }.join(" ")
    end

    def route_to_human!(batch:, reason:)
      Handoffs::Activate.call(
        conversation: conversation,
        account: account,
        reason: reason,
        batch: batch
      )
    rescue StandardError => e
      Rails.logger.error("process_ai_turn.route_to_human_failed conversation_id=#{conversation.id} error=#{e.message}")
    end
  end
end
