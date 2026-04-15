module Instagram
  module Recorders
    class OutgoingRecorder < BaseRecorder
      def call(recipient_id:, response_payload:, content: nil, in_reply_to_platform_message_id: nil, role: :assistant, status_slug: "message_sent", disposition_slug: nil, llm_metadata: {}, sent_at: Time.current, incoming_webhook: nil)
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
          status: status,
          disposition: disposition,
          sent_at: timestamp,
          payload: response_payload
        )
        message.save!

        upsert_llm_metadata!(message: message, payload: llm_metadata)

        conversation_attributes = { last_message_at: timestamp }
        conversation_attributes[:last_human_message_at] = timestamp if role.to_s == "human"
        conversation.update!(conversation_attributes)
        contact.update!(last_seen_at: timestamp)

        message
      end
    end
  end
end
