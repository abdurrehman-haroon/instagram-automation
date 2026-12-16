module Dms
  class ProcessAiTurn
    PRICE_TALK = /\bprices?\b|\bpriced\b|\bcosts?\b|\brupees?\b|£|\bqeemat\b|\bkeemat\b|قیمت/i
    FIRST_AI_MESSAGE_DISCLAIMER = "Faradini AI note: I’m an automated assistant and can make mistakes. Our team confirms final price, availability, and order details.".freeze

    Result = Struct.new(:status, :reenqueue_at, keyword_init: true) do
      def reenqueue?
        status == :reenqueue
      end
    end

    def initialize(inbound_message:, account: InstagramAccount.singleton)
      @inbound_message = inbound_message
      @conversation = inbound_message.instagram_conversation
      @account = account
    end

    def call
      delivery_error = nil
      result = conversation.with_lock do
        conversation.reload
        preflight = Workflow::Turns::Preflight.new(
          conversation: conversation,
          business_content: business_content
        ).call
        return Result.new(status: preflight.status, reenqueue_at: preflight.reenqueue_at) if preflight.terminal?

        transcriber = Ai::VoiceTranscriber.new
        preflight.batch.messages.each { |message| transcriber.call(message) }

        if preflight.batch.only_acknowledgement?
          mark_processed!(preflight.batch)
          return Result.new(status: :noop)
        end
        current_state = state_with_contact_details(conversation.conversation_state)
        # A tapped button or a question for the other page needs no AI, so it is answered even when the AI reply limit is reached.
        button = Dms::QuickReplyAction.button_for(preflight.batch)
        other_page = Dms::OtherPageRedirect.new(batch: preflight.batch, state: current_state)
        to_other_page = button.nil? && other_page.matches?
        if button.nil? && !to_other_page && reply_limit_reached?
          mark_processed!(preflight.batch)
          Handoffs::Activate.call(conversation: conversation, account: account, reason: "reply_limit", batch: preflight.batch)
          return Result.new(status: :suppressed)
        end

        details = Workflow::Contacts::DetailExtractor.new(inbound_batch: preflight.batch).call
        business_notes = Knowledge::BusinessNotes.new(business_content: business_content).call
        post_details = button || to_other_page ? [] : Instagram::OwnPostDetails.new(account: account).call(preflight.batch.shared_content)
        link_prices = button || to_other_page ? [] : CustomOrders::LinkPrice.new.call(preflight.batch.external_product_links)
        composer_result = if button
          Dms::QuickReplyAction.new(button: button, state: current_state).call
        elsif to_other_page
          other_page.call
        else
          Ai::ReplyComposer.new(
            conversation: conversation,
            batch: preflight.batch,
            state: current_state,
            details: details,
            business_context: business_notes,
            post_details: post_details,
            link_prices: CustomOrders::PriceReply.covered(link_prices)
          ).call
        end
        fix_language!(composer_result, preflight.batch)
        Workflow::FactsCheck.new(facts: composer_result["facts"] || {}, batch: preflight.batch, reply_text: composer_result["reply_text"]).call
        # The AI noticed a question for the other page that no topic word caught: send the same fixed reply.
        if composer_result.dig("facts", "other_page") && !to_other_page && other_page.enabled?
          composer_result = other_page.call(language: composer_result.dig("facts", "language"))
        end
        # An existing customer asking about their order: the team answers, never the AI.
        if composer_result.dig("facts", "existing_order") && !composer_result.dig("facts", "other_page")
          composer_result = Dms::OrderStatusReply.new.call(language: composer_result.dig("facts", "language"))
        end
        facts = composer_result.fetch("facts")
        prices = link_prices + screenshot_prices(facts)
        for_other_page = facts["other_page"] && other_page.enabled?
        # Fixed replies that are not about buying something new: no lead, buttons or follow-up.
        not_a_lead = for_other_page || facts["existing_order"]

        resolver = Workflow::StateResolver.new(current_state: current_state, batch: preflight.batch, details: details, facts: facts)
        new_state = resolver.call
        new_state["conversation_kind"] = "other_page" if for_other_page
        new_state["custom_order_prices"] = remembered_prices(current_state, prices) unless not_a_lead
        before_turn = conversation.slice(:conversation_state, :status, :disposition)
        conversation.update!(conversation_state: new_state)
        sync_contact_details!(state: new_state, details: details, facts: facts)
        conversation.apply_workflow_status!(state: new_state)
        level = resolver.lead_level(new_state) unless not_a_lead
        conversation.raise_lead_level!(level) if level
        route_to_human!(batch: preflight.batch, state: new_state, reason: "user_requested_human") if facts["wants_human"]
        route_to_human!(batch: preflight.batch, state: new_state, reason: Dms::OrderStatusReply::REASON) if facts["existing_order"]
        route_to_human!(batch: preflight.batch, state: new_state, reason: "ready_for_human_followup") if new_state["ready_for_human_followup"]

        # They were already answered politely once; another such message gets no reply.
        if facts["inappropriate"] && current_state["inappropriate_quiet"]
          mark_processed!(preflight.batch)
          next Result.new(status: :suppressed)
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
          mark_processed!(preflight.batch)
          next Result.new(status: :suppressed)
        end
        metadata = (composer_result["llm_metadata"] || {}).merge("conversation_state" => new_state)
        quick_replies = not_a_lead ? [] : Dms::QuickReplyPicker.new(conversation: conversation, batch: preflight.batch, state: new_state).call

        begin
          Dms::Sender.new(account: account, conversation: conversation).call(
            reply_text: reply_text,
            metadata: metadata,
            quick_replies: quick_replies,
            reply_to_platform_message_id: preflight.batch.latest_message.platform_message_id
          )
        rescue MetaGraph::Error => e
          # Raising here would roll back the failed message Sender just recorded, so commit first.
          delivery_error = e
          # The customer never saw this reply, so forget it was asked. Keep a handoff: the team has been emailed.
          conversation.update!(before_turn) unless conversation.handoff_active?
          next
        end

        mark_processed!(preflight.batch)
        book_follow_up!(state: new_state) unless not_a_lead

        Result.new(status: :processed)
      end
      raise delivery_error if delivery_error

      result
    end

    private

    attr_reader :account, :conversation, :inbound_message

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

    def state_with_contact_details(state)
      hydrated = InstagramConversation.normalize_conversation_state(state).deep_dup
      contact = conversation.instagram_contact
      return hydrated if contact.blank?

      details = hydrated.fetch("customer_details").deep_dup
      details["phone"] ||= contact.phone_number.to_s.strip.presence
      details["city"] ||= contact.city.to_s.strip.presence
      hydrated["customer_details"] = details

      InstagramConversation.normalize_conversation_state(hydrated)
    end

    # Only after asking for something, or once a product came up. The job checks again before sending.
    def book_follow_up!(state:)
      settings = DmSetting.current
      return unless settings.follow_up_enabled
      return if conversation.handoff_active? || state["refused"].any? || state["inappropriate_quiet"]

      minutes = if %w[phone city].include?(state["last_asked"]) then settings.follow_up_after_ask_minutes
      elsif state["product_reference_value"].present? then settings.follow_up_after_product_minutes
      end
      return if minutes.nil?

      reply_id = conversation.instagram_messages.not_failed.maximum(:id)
      ActiveRecord.after_all_transactions_commit do
        Instagram::FollowUpJob.set(wait: minutes.minutes).perform_later(conversation.id, reply_id)
      end
    end

    # The customer's own words decide the language when they tell. Otherwise the AI's guess stays,
    # except that it sometimes calls Roman Urdu "urdu": urdu means Urdu script, and these words have none.
    def fix_language!(composer_result, batch)
      facts = composer_result["facts"] || {}
      text = batch.messages.filter_map(&:customer_text).join(" ")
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
      reply_text.split(/(?<=[.?!؟۔])\s+/).reject { |sentence| sentence.match?(PRICE_TALK) }.join(" ")
    end

    # Every item priced so far in this chat, newest last, for the team's summary.
    def remembered_prices(state, prices)
      found = prices.select { |price| price["found"] }
      (state["custom_order_prices"].to_a + found).reverse.uniq { |price| price["link"] || price.values_at("name", "amount") }.reverse.last(10)
    end

    def mark_processed!(batch)
      conversation.update!(last_ai_processed_message_id: batch.last_message_id, ai_batch_until: nil)
    end

    def reply_limit_reached?
      sent_last_hour = conversation.instagram_messages.outbound_scope.assistant_scope.not_failed
        .where("instagram_messages.created_at > ?", 1.hour.ago)
        .count
      sent_last_hour >= DmSetting.current.ai_replies_per_hour
    end

    def sync_contact_details!(state:, details:, facts:)
      contact = conversation.instagram_contact
      return if contact.blank?

      phone = details["phone_number"].presence || contact.phone_number.presence || state.dig("customer_details", "phone")
      # A city the customer has just given replaces the saved one.
      city = details["city_value"].presence || facts["city"].presence || contact.city.presence
      attrs = { phone_number: phone, city: city }.compact.reject { |field, value| contact.public_send(field) == value }

      contact.update!(attrs) if attrs.any?
    end

    def route_to_human!(batch:, state:, reason:)
      Handoffs::Activate.call(
        conversation: conversation,
        account: account,
        reason: reason,
        batch: batch,
        conversation_state: state
      )
    rescue StandardError => e
      Rails.logger.error("process_ai_turn.route_to_human_failed conversation_id=#{conversation.id} error=#{e.message}")
    end
  end
end
