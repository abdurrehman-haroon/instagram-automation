module Dms
  class Recorder
    # Messages that carry an item a later "how much is this?" can point at.
    ITEM_MESSAGE_TYPES = %w[image video shared_post story_reply story_mention ad_reply].freeze

    def initialize(account: InstagramAccount.singleton)
      @account = account
    end

    def record_inbound!(webhook:)
      return unless account.connected?
      return unless webhook&.message_event?

      event = webhook.event
      sender_id = event.dig("sender", "id").to_s
      return if sender_id.blank?

      timestamp = parse_timestamp(event["timestamp"])
      contact = upsert_contact!(sender_id: sender_id, timestamp: timestamp, payload: event.dig("sender") || {})
      conversation = upsert_conversation!(
        contact: contact,
        entry: webhook.entry_payload,
        payload: webhook.payload,
        timestamp: timestamp
      )

      payload_data = incoming_message_payload(webhook: webhook)
      return if ignorable_message_event?(webhook: webhook, payload_data: payload_data)

      message = find_or_build_message(platform_message_id: webhook.message_payload["mid"])
      was_new_record = message.new_record?
      message.assign_attributes(
        instagram_contact: contact,
        instagram_conversation: conversation,
        incoming_webhook: webhook,
        direction: "inbound",
        role: :customer,
        platform_message_id: webhook.message_payload["mid"],
        content: webhook.message_payload["text"],
        message_type: InstagramMessage.type_for(webhook.message_payload),
        status: status_for_slug!("message_received"),
        received_at: timestamp,
        sent_at: timestamp,
        payload: payload_data
      )
      message.save!

      update_batch_state!(conversation: conversation, timestamp: timestamp, message: (message if was_new_record))
      contact.update!(last_seen_at: timestamp || Time.current)
      message
    end

    def record_echo!(webhook:)
      return unless account.connected?
      return unless webhook&.message_event?

      recipient_id = webhook.event.dig("recipient", "id").to_s
      return if recipient_id.blank?

      record_outbound!(
        recipient_id: recipient_id,
        response_payload: {
          "message_id" => webhook.message_payload["mid"],
          "entry" => webhook.entry_payload,
          "event" => webhook.event,
          "message" => webhook.message_payload
        }.compact,
        content: webhook.message_payload["text"],
        role: :human,
        status_slug: "message_sent",
        llm_metadata: { "echo_message" => true },
        sent_at: parse_timestamp(webhook.event["timestamp"]),
        incoming_webhook: webhook
      )
    end

    def record_outbound!(recipient_id:, response_payload:, content: nil, in_reply_to_platform_message_id: nil, role: :assistant, status_slug: "message_sent", disposition_slug: nil, llm_metadata: {}, sent_at: Time.current, incoming_webhook: nil, message_type: nil)
      return unless account.connected?
      return if recipient_id.blank?

      timestamp = sent_at || Time.current
      contact = upsert_contact!(sender_id: recipient_id, timestamp: timestamp, payload: {})
      conversation = upsert_conversation!(
        contact: contact,
        entry: nil,
        payload: response_payload,
        timestamp: timestamp
      )

      message_id = response_payload["message_id"] || response_payload["mid"]
      message = find_or_build_message(platform_message_id: message_id)
      status = status_for_slug!(status_slug)
      disposition = disposition_for_status(status: status, slug: disposition_slug)

      message.assign_attributes(
        instagram_contact: contact,
        instagram_conversation: conversation,
        incoming_webhook: incoming_webhook,
        direction: "outbound",
        role: role,
        platform_message_id: message_id,
        in_reply_to_platform_message_id: in_reply_to_platform_message_id,
        content: content,
        # The team's own messages (echoes) carry Instagram's message object; the bot's replies are text.
        message_type: message_type || InstagramMessage.type_for(response_payload["message"]),
        status: status,
        disposition: disposition,
        sent_at: timestamp,
        payload: response_payload
      )
      message.save!
      message.record_llm_metadata!(llm_metadata)

      conversation_attributes = { last_message_at: timestamp }
      conversation_attributes[:last_human_message_at] = timestamp if role.to_s == "human"
      conversation.update!(conversation_attributes)
      contact.update!(last_seen_at: timestamp)

      message
    end

    private

    attr_reader :account

    def upsert_contact!(sender_id:, timestamp:, payload:)
      result = InstagramContact.upsert_from_instagram_identity!(
        ig_scoped_user_id: sender_id,
        seen_at: timestamp,
        payload: payload.presence || {}
      )
      contact = result&.contact
      Instagram::SyncContactProfileJob.perform_later(contact.id) if contact && result.sync_profile?
      contact
    end

    def upsert_conversation!(contact:, entry:, payload:, timestamp:)
      InstagramConversation.find_or_initialize_by(instagram_contact: contact).tap do |conversation|
        conversation.platform_conversation_id ||= entry&.fetch("id", nil).to_s.presence
        conversation.started_at ||= timestamp || Time.current
        conversation.last_message_at = [ conversation.last_message_at, timestamp ].compact.max || Time.current
        conversation.payload = payload if conversation.payload.blank? || conversation.payload == {}
        conversation.save!
      end
    end

    def find_or_build_message(platform_message_id:)
      if platform_message_id.present?
        InstagramMessage.find_or_initialize_by(platform_message_id: platform_message_id)
      else
        InstagramMessage.new
      end
    end

    def parse_timestamp(raw_timestamp)
      return if raw_timestamp.blank?

      value = raw_timestamp.to_i
      return Time.zone.at(value / 1000.0) if value > 999_999_999_999

      Time.zone.at(value)
    end

    def incoming_message_payload(webhook:)
      {
        entry: webhook.entry_payload,
        event: webhook.event,
        message: webhook.message_payload,
        shared_content: Workflow::Contacts::SharedContentExtractor.new.call(message_payload: webhook.message_payload),
        external_product_links: Workflow::Contacts::ExternalProductLinkExtractor.new.call(text: webhook.message_payload["text"])
      }.compact
    end

    def ignorable_message_event?(webhook:, payload_data:)
      text_blank = webhook.message_payload["text"].to_s.strip.blank?
      no_reference_data = Array(payload_data[:shared_content]).blank? && Array(payload_data[:external_product_links]).blank?
      attachments = Array(webhook.message_payload["attachments"])
      template_only = attachments.present? && attachments.all? { |attachment| attachment.dig("type").to_s == "template" }
      text_blank && no_reference_data && template_only
    end

    def update_batch_state!(conversation:, timestamp:, message:)
      attributes = { last_message_at: timestamp || Time.current }

      if message
        attributes[:follow_up_sent_at] = nil
        unanswered = conversation.instagram_messages.inbound_scope.customer_scope
          .where("instagram_messages.id > ?", conversation.last_ai_processed_message_id || 0)
        item_sent = unanswered.where(message_type: ITEM_MESSAGE_TYPES).exists? || unanswered.where("content ~* 'https?://'").exists?
        # The latest message decides: a question after "hi" is answered sooner than the "hi" alone.
        attributes[:ai_batch_until] = Messaging::Batching::ReplyWait.new
          .answer_at(text: message.content, first_unanswered_at: unanswered.minimum(:created_at) || Time.current, item_sent: item_sent)
      end

      conversation.update!(attributes)
    end

    def status_for_slug!(slug)
      InstagramMessage.status_by_slug!(slug)
    end

    def disposition_for_status(status:, slug:)
      if slug.present?
        return status.dispositions.active.find_by!(slug: slug)
      end

      return nil unless status.requires_disposition?

      status.dispositions.active.first
    end
  end
end
