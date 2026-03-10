module Instagram
  class MessageRecorder
    def initialize(account: InstagramAccount.singleton)
      @account = account
    end

    def record_incoming!(event:, entry:, payload:, incoming_webhook: nil)
      return unless account.connected?
      ensure_persisted_account!

      sender_id = event.dig("sender", "id").to_s
      return if sender_id.blank?

      timestamp = parse_timestamp(event["timestamp"])
      contact = upsert_contact!(sender_id: sender_id, timestamp: timestamp, payload: event.dig("sender") || {})
      conversation = upsert_conversation!(
        contact: contact,
        entry: entry,
        payload: payload,
        timestamp: timestamp,
        page_account_id: event.dig("recipient", "id")
      )

      message = find_or_build_message(
        external_message_id: event.dig("message", "mid")
      )

      message.assign_attributes(
        instagram_account: account,
        instagram_contact: contact,
        instagram_conversation: conversation,
        incoming_webhook: incoming_webhook,
        direction: "inbound",
        role: "customer",
        source: "instagram",
        event_type: "message",
        message_type: infer_message_type(event["message"] || {}),
        external_message_id: event.dig("message", "mid"),
        platform_message_id: event.dig("message", "mid"),
        content: event.dig("message", "text"),
        text: event.dig("message", "text"),
        status: "received",
        received_at: timestamp,
        sent_at: timestamp,
        raw_payload: {
          entry: entry,
          event: event,
          message: event["message"]
        }.compact,
        payload: {
          entry: entry,
          event: event,
          message: event["message"]
        }.compact
      )
      message.save!

      conversation.update!(last_message_at: timestamp || Time.current)
      contact.update!(last_seen_at: timestamp || Time.current)

      message
    end

    def record_outgoing!(recipient_id:, response_payload:, text: nil, reply_to_platform_message_id: nil, role: "assistant", status: "sent", llm_metadata: {})
      return unless account.connected?
      return if recipient_id.blank?
      ensure_persisted_account!

      timestamp = Time.current
      contact = upsert_contact!(sender_id: recipient_id, timestamp: timestamp, payload: {})
      conversation = upsert_conversation!(
        contact: contact,
        entry: nil,
        payload: response_payload,
        timestamp: timestamp,
        page_account_id: account.ig_user_id
      )

      message = find_or_build_message(
        external_message_id: response_payload["message_id"]
      )

      message.assign_attributes(
        instagram_account: account,
        instagram_contact: contact,
        instagram_conversation: conversation,
        direction: "outbound",
        role: role,
        source: "instagram",
        event_type: "message",
        message_type: "text",
        external_message_id: response_payload["message_id"],
        platform_message_id: response_payload["message_id"],
        content: text,
        text: text,
        status: status,
        sent_at: timestamp,
        reply_to_platform_message_id: reply_to_platform_message_id,
        raw_payload: response_payload,
        llm_metadata: llm_metadata,
        payload: response_payload
      )
      message.save!

      conversation.update!(last_message_at: timestamp)
      contact.update!(last_seen_at: timestamp)

      message
    end

    private

    attr_reader :account

    def ensure_persisted_account!
      account.save! if account.new_record?
    end

    def upsert_contact!(sender_id:, timestamp:, payload:)
      account.instagram_contacts.find_or_initialize_by(ig_scoped_user_id: sender_id).tap do |contact|
        contact.last_seen_at = [contact.last_seen_at, timestamp].compact.max
        contact.payload = (contact.payload || {}).merge(payload)
        contact.save!
      end
    end

    def upsert_conversation!(contact:, entry:, payload:, timestamp:, page_account_id:)
      account.instagram_conversations.find_or_initialize_by(instagram_contact: contact).tap do |conversation|
        conversation.platform_conversation_id ||= entry&.fetch("id", nil).to_s.presence
        conversation.instagram_thread_id ||= entry&.fetch("id", nil).to_s.presence
        conversation.instagram_user_id ||= contact.ig_scoped_user_id
        conversation.page_account_id ||= page_account_id.presence || account.ig_user_id
        conversation.started_at ||= timestamp || Time.current
        conversation.last_message_at = [conversation.last_message_at, timestamp].compact.max || Time.current
        conversation.payload = payload if conversation.payload.blank? || conversation.payload == {}
        conversation.save!
      end
    end

    def find_or_build_message(external_message_id:)
      if external_message_id.present?
        account.instagram_messages.find_or_initialize_by(external_message_id: external_message_id)
      else
        account.instagram_messages.new
      end
    end

    def parse_timestamp(raw_timestamp)
      return if raw_timestamp.blank?

      value = raw_timestamp.to_i
      return Time.zone.at(value / 1000.0) if value > 999_999_999_999

      Time.zone.at(value)
    end

    def infer_message_type(message)
      return "quick_reply" if message["quick_reply"].present?
      return Array(message["attachments"]).first["type"] if Array(message["attachments"]).first&.dig("type").present?
      return "text" if message["text"].present?

      "unknown"
    end
  end
end
