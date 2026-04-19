module Messaging
  module Recorders
    class IncomingRecorder < BaseRecorder
      def call(event:, entry:, payload:, incoming_webhook: nil)
        return unless account.connected?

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

        payload_data = incoming_message_payload(entry: entry, event: event)
        return if ignorable_message_event?(event: event, payload_data: payload_data)

        message = find_or_build_message(platform_message_id: event.dig("message", "mid"))
        was_new_record = message.new_record?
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
          payload: payload_data
        )
        message.save!

        Messaging::Recorders::ConversationBatchState.new(
          conversation: conversation,
          messaging_policy: messaging_policy
        ).update_after_incoming!(timestamp: timestamp, new_message: was_new_record)
        contact.update!(last_seen_at: timestamp || Time.current)

        message
      end

      private

      def incoming_message_payload(entry:, event:)
        shared_content = Workflow::Contacts::SharedContentExtractor.new.call(
          message_payload: event["message"] || {}
        )
        external_product_links = Workflow::Contacts::ExternalProductLinkExtractor.new.call(
          text: event.dig("message", "text")
        )
        {
          entry: entry,
          event: event,
          message: event["message"],
          shared_content: shared_content,
          external_product_links: external_product_links
        }.compact
      end

      def ignorable_message_event?(event:, payload_data:)
        text_blank = event.dig("message", "text").to_s.strip.blank?
        no_reference_data = Array(payload_data[:shared_content]).blank? && Array(payload_data[:external_product_links]).blank?
        attachments = Array(event.dig("message", "attachments"))
        template_only = attachments.present? && attachments.all? { |attachment| attachment.dig("type").to_s == "template" }
        text_blank && no_reference_data && template_only
      end
    end
  end
end
