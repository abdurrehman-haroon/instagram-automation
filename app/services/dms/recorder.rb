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

      stored_payload = incoming_message_payload(webhook: webhook)
      return if ignorable_message_event?(webhook: webhook, stored_payload: stored_payload)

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
        status: InstagramMessage.status_by_slug!("message_received"),
        received_at: timestamp,
        sent_at: timestamp,
        payload: stored_payload
      )
      message.save!
      save_media_later(message)

      # A new message from the customer means the follow-up for the last one is no longer needed.
      conversation_changes = { last_message_at: timestamp || Time.current }
      conversation_changes[:follow_up_sent_at] = nil if was_new_record
      conversation.update!(conversation_changes)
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
        status: InstagramMessage.status_by_slug!("message_sent"),
        sent_at: sent_at,
        payload: { "message_id" => webhook.message_payload["mid"], "entry" => webhook.entry_payload, "event" => webhook.event, "message" => webhook.message_payload }.compact,
        llm_metadata: { "echo_message" => true }
      )
      message.save!
      save_media_later(message)

      conversation.update!(last_message_at: sent_at, last_human_message_at: sent_at)
      contact.update!(last_seen_at: sent_at)
      message
    end

    private

    attr_reader :account

    def upsert_contact!(sender_id:, timestamp:, payload:)
      upsert = InstagramContact.upsert_from_instagram_identity!(
        ig_scoped_user_id: sender_id,
        seen_at: timestamp,
        payload: payload.presence || {}
      )
      contact = upsert&.contact
      Instagram::SyncContactProfileJob.perform_later(contact.id) if contact && upsert.sync_profile?
      contact
    end

    def upsert_conversation!(contact:, entry:, payload:, timestamp:)
      conversation = InstagramConversation.find_or_initialize_by(instagram_contact: contact)
      conversation.platform_conversation_id ||= entry&.dig("id").to_s.presence
      conversation.started_at ||= timestamp || Time.current
      conversation.last_message_at = [ conversation.last_message_at, timestamp ].compact.max || Time.current
      conversation.payload = payload if conversation.payload.blank?
      conversation.save!
      conversation
    end

    def save_media_later(message)
      return if message.image_urls.empty? && message.audio_url.blank? && message.shared_media.file_urls.empty?

      ActiveRecord.after_all_transactions_commit { Instagram::SaveMediaJob.perform_later(message.id) }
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

    # Instagram's own templates (such as ad cards) with no text, post or link: nothing to answer.
    def ignorable_message_event?(webhook:, stored_payload:)
      text_blank = webhook.message_payload["text"].to_s.strip.blank?
      no_reference_data = Array(stored_payload[:shared_content]).blank? && Array(stored_payload[:external_product_links]).blank?
      attachments = Array(webhook.message_payload["attachments"])
      template_only = attachments.present? && attachments.all? { |attachment| attachment["type"].to_s == "template" }
      text_blank && no_reference_data && template_only
    end
  end
end
