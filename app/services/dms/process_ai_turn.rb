module Dms
  class ProcessAiTurn
    PRICE_TALK = /\bprices?\b|\bpriced\b|\bcosts?\b|\brupees?\b|£|\bqeemat\b|\bkeemat\b|قیمت/i
    # A sentence that also says how long delivery takes is kept: that part of the answer is not in the price reply.
    DELIVERY_TIME = /\b(?:days?|weeks?|din|hafte|hafton)\b|دن|ہفتے/i
    FIRST_AI_MESSAGE_DISCLAIMER = "Faradini AI note: I’m an automated assistant and can make mistakes. Our team confirms final price, availability, and order details.".freeze

    # Newer messages restart the turn this many times; then a reply is sent so a fast typer still gets an answer.
    MAX_DROPPED_DRAFTS = 3
    MAX_ROUNDS = 8
    # Longer than any turn, so a worker that crashed doesn't keep the conversation for long.
    CLAIM_LENGTH = 3.minutes

    Result = Struct.new(:status, :last_message_id, keyword_init: true)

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
      preflight = Workflow::Turns::Preflight.new(
        conversation: conversation,
        business_content: business_content
      ).call
      return Result.new(status: preflight.status) if preflight.terminal?

      batch = preflight.batch
      Instagram::ShowTypingJob.perform_later(conversation.id) if show_typing
      transcriber = Ai::VoiceTranscriber.new
      batch.messages.each { |message| transcriber.call(message) }

      # A newer message makes this turn start again with it: the photo after "how much is this?", the question
      # after "hi". Asked again while the AI writes, so the AI is stopped as soon as one arrives.
      newer_arrived = -> { may_drop_draft && newer_messages_than?(batch.last_message_id) }
      return Result.new(status: :superseded, last_message_id: batch.last_message_id) if newer_arrived.call

      if batch.only_acknowledgement?
        mark_processed!(batch)
        return Result.new(status: :noop, last_message_id: batch.last_message_id)
      end
      current_state = conversation.chat_state
      # A tapped button, a question for the other page or a request for a person needs no AI, so it is answered
      # even when the AI reply limit is reached.
      button = Dms::QuickReplyAction.button_for(batch)
      other_page = Dms::OtherPageRedirect.new(batch: batch, state: current_state)
      to_other_page = button.nil? && other_page.matches?
      to_person = button.nil? && !to_other_page && Dms::PersonRequest.asked?(customer_text(batch))
      fixed_reply = button || to_other_page || to_person
      if !fixed_reply && reply_limit_reached?
        conversation.with_lock do
          mark_processed!(batch)
          Handoffs::Activate.call(conversation: conversation, account: account, reason: "reply_limit", batch: batch)
        end
        return Result.new(status: :suppressed, last_message_id: batch.last_message_id)
      end

      details = Workflow::Contacts::DetailExtractor.new(inbound_batch: batch).call
      business_notes = Knowledge::BusinessNotes.new(business_content: business_content).call
      post_details = fixed_reply ? [] : Instagram::OwnPostDetails.new(account: account).call(batch.shared_content)
      link_prices = fixed_reply ? [] : CustomOrders::LinkPrice.new.call(batch.external_product_links)
      items = Leads::TurnItems.new(conversation: conversation, batch: batch, link_prices: link_prices)
      composer_result = if button
        Dms::QuickReplyAction.new(button: button, state: current_state, contact: conversation.instagram_contact, has_items: items.any?).call
      elsif to_other_page
        other_page.call
      elsif to_person
        Dms::PersonRequest.new.call(language: Dms::MessageLanguage.guess(customer_text(batch)) || current_state["language"])
      else
        Ai::ReplyComposer.new(
          conversation: conversation,
          batch: batch,
          state: current_state,
          items: items,
          details: details,
          business_context: business_notes,
          post_details: post_details,
          link_prices: CustomOrders::PriceReply.covered(link_prices),
          stop_if: newer_arrived
        ).call
      end
      return Result.new(status: :superseded, last_message_id: batch.last_message_id) if composer_result.nil?
      fix_language!(composer_result, batch, current_state)
      Workflow::FactsCheck.new(facts: composer_result["facts"] || {}, batch: batch, reply_text: composer_result["reply_text"]).call
      # The AI noticed a question for the other page that no topic word caught: send the same fixed reply.
      if composer_result.dig("facts", "other_page") && !to_other_page && other_page.enabled?
        composer_result = other_page.call(language: composer_result.dig("facts", "language"))
      end
      # An existing customer asking about their order: the team answers, never the AI.
      if composer_result.dig("facts", "existing_order") && !composer_result.dig("facts", "other_page")
        composer_result = Dms::OrderStatusReply.new.call(language: composer_result.dig("facts", "language"))
      end
      # Asked for a person in words no phrase caught: the same fixed reply as when one did.
      if composer_result.dig("facts", "wants_human") && !composer_result.dig("facts", "other_page") && !composer_result.dig("facts", "existing_order")
        composer_result = Dms::PersonRequest.new.call(language: composer_result.dig("facts", "language"))
      end
      facts = composer_result.fetch("facts")
      prices = link_prices + screenshot_prices(facts)
      for_other_page = facts["other_page"] && other_page.enabled?
      # Fixed replies that are not about buying something new: no lead, buttons or follow-up.
      not_a_lead = for_other_page || facts["existing_order"]

      delivery_error = nil
      result = conversation.with_lock do
        if may_drop_draft && newer_messages_than?(batch.last_message_id)
          Rails.logger.info("process_ai_turn.draft_dropped conversation_id=#{conversation.id} last_message_id=#{batch.last_message_id}")
          next Result.new(status: :superseded, last_message_id: batch.last_message_id)
        end
        # The team may have replied while the AI was writing.
        next Result.new(status: :suppressed) if conversation.handoff_cooldown_active?(business_content: business_content)

        contact = conversation.instagram_contact
        phone_given = details["phone_number"].present?
        sync_contact_details!(details: details, facts: facts)
        lead = not_a_lead ? conversation.open_lead : items.record!(facts: facts, phone_given: phone_given)
        new_state = Workflow::StateResolver.new(current_state: current_state, details: details, facts: facts, lead: lead, contact: contact).call
        lead&.raise_stage!(lead.stage_for(contact, phone_given: phone_given, settled: Workflow::StateResolver.settled(new_state)))
        before_turn = conversation.slice(*InstagramConversation::CHAT_STATE_COLUMNS, "status_id", "disposition_id")
        conversation.update!(new_state.slice(*InstagramConversation::CHAT_STATE_COLUMNS))
        conversation.apply_workflow_status!
        route_to_human!(batch: batch, reason: Dms::PersonRequest::REASON) if facts["wants_human"]
        route_to_human!(batch: batch, reason: Dms::OrderStatusReply::REASON) if facts["existing_order"]
        # The team is emailed once per lead, when it has everything they need.
        if lead&.stage == "ready" && lead.emailed_at.nil?
          route_to_human!(batch: batch, reason: "ready_for_human_followup")
          lead.update!(emailed_at: Time.current)
        end

        # They were already answered politely once; another such message gets no reply.
        if facts["inappropriate"] && current_state["inappropriate_quiet"]
          mark_processed!(batch)
          next Result.new(status: :suppressed, last_message_id: batch.last_message_id)
        end

        reply_text = Workflow::ReplyGuardrails.new(
          reply_text: composer_result["reply_text"],
          approved_text: [ *business_notes.map(&:content), *post_details ].join("\n")
        ).call
        # The prices from their links go first, exactly as the websites show them.
        price_reply = CustomOrders::PriceReply.new(prices: prices, language: facts["language"]).call unless not_a_lead
        reply_text = without_price_talk(reply_text) if price_reply
        reply_text = [ price_reply, reply_text ].compact_blank.join("\n\n")
        reply_text = append_first_ai_message_disclaimer(reply_text)
        if repeat_of_last_reply?(reply_text)
          Rails.logger.info("process_ai_turn.repeat_not_sent conversation_id=#{conversation.id}")
          mark_processed!(batch)
          next Result.new(status: :suppressed, last_message_id: batch.last_message_id)
        end
        metadata = (composer_result["llm_metadata"] || {}).merge("conversation_state" => new_state)
        quick_replies = not_a_lead ? [] : Dms::QuickReplyPicker.new(conversation: conversation, batch: batch, state: new_state, lead: lead).call

        begin
          Dms::Sender.new(account: account, conversation: conversation).call(
            reply_text: reply_text,
            metadata: metadata,
            quick_replies: quick_replies,
            reply_to_platform_message_id: batch.latest_message.platform_message_id
          )
        rescue MetaGraph::Error => e
          # Raising here would roll back the failed message Sender just recorded, so commit first.
          delivery_error = e
          # The customer never saw this reply, so forget it was asked. Keep a handoff: the team has been emailed.
          conversation.update!(before_turn) unless conversation.handoff_active?
          next
        end

        mark_processed!(batch)
        book_follow_up!(state: new_state, lead: lead) unless not_a_lead
        ActiveRecord.after_all_transactions_commit { Instagram::ChatSummaryJob.perform_later(conversation.id) }

        Result.new(status: :processed, last_message_id: batch.last_message_id)
      end
      raise delivery_error if delivery_error

      result
    end

    def business_content
      @business_content ||= account.business_content || InstagramAccountBusinessContent.new(instagram_account: account)
    end

    # The customer already has this exact text: sending it again only shows the bot is stuck.
    def repeat_of_last_reply?(reply_text)
      last_reply = conversation.instagram_messages.outbound_scope.assistant_scope.not_failed.recent_first.first
      last_reply.present? && last_reply.content.to_s.squish == reply_text.squish
    end

    def append_first_ai_message_disclaimer(reply_text)
      return reply_text unless first_ai_reply?

      [ reply_text, FIRST_AI_MESSAGE_DISCLAIMER ].join("\n\n")
    end

    def first_ai_reply?
      !conversation.instagram_messages.outbound_scope.assistant_scope.not_failed.exists?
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
      price && price["currency"] == "GBP" ? [ { "link" => nil, "found" => true, **price } ] : []
    end

    # The price check covers prices, so the AI's own sentences about them would only repeat or contradict it.
    def without_price_talk(reply_text)
      reply_text.split(/(?<=[.?!؟۔])\s+/).reject { |sentence| sentence.match?(PRICE_TALK) && !sentence.match?(DELIVERY_TIME) }.join(" ")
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
    def sync_contact_details!(details:, facts:)
      contact = conversation.instagram_contact
      attrs = {
        phone_number: details["phone_number"].presence,
        city: details["city_value"].presence || facts["city"].presence,
        address: facts["address"].presence,
        language: facts["language"].presence_in(InstagramContact::LANGUAGES)
      }.compact.reject { |field, value| contact.public_send(field) == value }
      return if attrs.empty?

      attrs[:details_updated_at] = Time.current if attrs.except(:language).any?
      contact.update!(attrs)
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
