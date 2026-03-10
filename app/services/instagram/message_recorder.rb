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
        timestamp: timestamp
      )

      message = find_or_build_message(
        platform_message_id: event.dig("message", "mid")
      )

      message.assign_attributes(
        instagram_contact: contact,
        instagram_conversation: conversation,
        incoming_webhook: incoming_webhook,
        direction: "inbound",
        role: :customer,
        platform_message_id: event.dig("message", "mid"),
        content: event.dig("message", "text"),
        status: status_for_slug!("message_received"),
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
      Workflow::DirectStatusUpdateGuard.allow { message.save! }

      conversation.update!(last_message_at: timestamp || Time.current)
      contact.update!(last_seen_at: timestamp || Time.current)

      message
    end

    def record_outgoing!(recipient_id:, response_payload:, content: nil, in_reply_to_platform_message_id: nil, role: :assistant, status_slug: "message_sent", disposition_slug: nil, llm_metadata: {})
      return unless account.connected?
      return if recipient_id.blank?
      ensure_persisted_account!

      timestamp = Time.current
      contact = upsert_contact!(sender_id: recipient_id, timestamp: timestamp, payload: {})
      conversation = upsert_conversation!(
        contact: contact,
        entry: nil,
        payload: response_payload,
        timestamp: timestamp
      )

      message = find_or_build_message(
        platform_message_id: response_payload["message_id"]
      )
      status = status_for_slug!(status_slug)
      disposition = disposition_for_status(status: status, slug: disposition_slug)

      message.assign_attributes(
        instagram_contact: contact,
        instagram_conversation: conversation,
        direction: "outbound",
        role: role,
        platform_message_id: response_payload["message_id"],
        content: content,
        status: status,
        disposition: disposition,
        sent_at: timestamp,
        raw_payload: (response_payload || {}).merge(
          "in_reply_to_platform_message_id" => in_reply_to_platform_message_id
        ).compact,
        payload: response_payload
      )
      Workflow::DirectStatusUpdateGuard.allow { message.save! }

      upsert_llm_metadata!(message: message, payload: llm_metadata)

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
      InstagramContact.find_or_initialize_by(ig_scoped_user_id: sender_id).tap do |contact|
        contact.last_seen_at = [contact.last_seen_at, timestamp].compact.max
        contact.payload = (contact.payload || {}).merge(payload)
        contact.save!
      end
    end

    def upsert_conversation!(contact:, entry:, payload:, timestamp:)
      InstagramConversation.find_or_initialize_by(instagram_contact: contact).tap do |conversation|
        conversation.platform_conversation_id ||= entry&.fetch("id", nil).to_s.presence
        conversation.started_at ||= timestamp || Time.current
        conversation.last_message_at = [conversation.last_message_at, timestamp].compact.max || Time.current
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

    def upsert_llm_metadata!(message:, payload:)
      return if payload.blank?

      record = message.instagram_message_llm_metadata || message.build_instagram_message_llm_metadata
      record.payload = payload
      record.save!
    end

    def status_for_slug!(slug)
      Status.ensure_message_defaults_for!
      Status.fetch_for_model!(model_name: "InstagramMessage", slug: slug)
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
