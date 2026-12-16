module Dms
  class Recorder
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

    # A message someone on the team sent from Instagram. Meta echoes it to the webhook, and it pauses the bot.
    def record_echo!(webhook:)
      return unless account.connected?
      return unless webhook&.message_event?

      recipient_id = webhook.event.dig("recipient", "id").to_s
      return if recipient_id.blank?

      sent_at = parse_timestamp(webhook.event["timestamp"]) || Time.current
      contact = upsert_contact!(sender_id: recipient_id, timestamp: sent_at, payload: {})
      conversation = upsert_conversation!(contact: contact, entry: webhook.entry_payload, payload: webhook.payload, timestamp: sent_at)

      message = find_or_build_message(platform_message_id: webhook.message_payload["mid"])
      message.assign_attributes(
        instagram_contact: contact,
        instagram_conversation: conversation,
        incoming_webhook: webhook,
        direction: "outbound",
        role: :human,
        platform_message_id: webhook.message_payload["mid"],
        content: webhook.message_payload["text"],
        message_type: InstagramMessage.type_for(webhook.message_payload),
        status: status_for_slug!("message_sent"),
        sent_at: sent_at,
        payload: { "message_id" => webhook.message_payload["mid"], "entry" => webhook.entry_payload, "event" => webhook.event, "message" => webhook.message_payload }.compact,
        llm_metadata: { "echo_message" => true }
      )
      message.save!

      conversation.update!(last_message_at: sent_at, last_human_message_at: sent_at)
      contact.update!(last_seen_at: sent_at)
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
      attributes[:follow_up_sent_at] = nil if message

      conversation.update!(attributes)
    end

    def status_for_slug!(slug)
      InstagramMessage.status_by_slug!(slug)
    end
  end
end
