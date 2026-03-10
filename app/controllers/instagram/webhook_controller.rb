require "json"
require "openssl"

module Instagram
  class WebhookController < ActionController::Base
    # IMPORTANT:
    # This controller intentionally keeps Meta's webhook contract untouched.
    # Do not wrap these responses with internal API envelopes.
    skip_forgery_protection

    def verify
      unless params["hub.mode"] == "subscribe" && secure_compare_verify_token(params["hub.verify_token"])
        render plain: "Forbidden", status: :forbidden and return
      end

      render plain: params["hub.challenge"].to_s
    end

    def receive
      raw_body = request.raw_post
      signature_valid = valid_signature?(raw_body)
      unless signature_valid || !enforce_signature?
        Rails.logger.warn("Instagram webhook rejected due to invalid signature")
        render plain: "Invalid signature", status: :unauthorized and return
      end

      payload = JSON.parse(raw_body)
      Rails.logger.info("instagram_webhook.received object=#{payload['object']} entries=#{Array(payload['entry']).size}")
      persist_payload_and_enqueue!(payload: payload, signature_valid: signature_valid)
      render plain: "EVENT_RECEIVED"
    rescue JSON::ParserError
      render plain: "Invalid JSON", status: :bad_request
    rescue StandardError => e
      Rails.logger.error("Instagram webhook error: #{e.class}: #{e.message}")
      render plain: "Webhook error", status: :internal_server_error
    end

    private

    def persist_payload_and_enqueue!(payload:, signature_valid:)
      Array(payload["entry"]).each do |entry|
        normalized_events = normalize_entry_events(entry)

        if normalized_events.empty?
          IncomingWebhook.create!(
            source: "meta_instagram",
            object_type: payload["object"].presence || "instagram",
            event_type: "unknown",
            entry_id: entry["id"].to_s.presence,
            signature_valid: signature_valid,
            received_at: Time.current,
            payload: { entry: entry, payload: payload }
          )
          next
        end

        normalized_events.each do |normalized|
          event = normalized.fetch(:event)
          event_type = normalized.fetch(:event_type)
          webhook = IncomingWebhook.create!(
            source: "meta_instagram",
            object_type: payload["object"].presence || "instagram",
            event_type: event_type,
            entry_id: entry["id"].to_s.presence,
            sender_id: event.dig("sender", "id").to_s.presence || event.dig("from", "id").to_s.presence,
            recipient_id: event.dig("recipient", "id").to_s.presence,
            message_id: detect_message_id(event),
            signature_valid: signature_valid,
            received_at: Time.current,
            payload: {
              entry: entry,
              field: normalized[:field],
              change: normalized[:change],
              event: event,
              payload: payload
            }.compact
          )

          next unless event_type == "message"
          next if event.dig("message", "is_echo")

          Instagram::ProcessIncomingMessageJob.perform_later(webhook.id)
          Rails.logger.info("instagram_webhook.enqueued webhook_id=#{webhook.id} event_type=#{event_type} message_id=#{webhook.message_id}")
        end
      end
    end

    def normalize_entry_events(entry)
      events = []

      Array(entry["messaging"]).each do |event|
        events << {
          field: "messaging",
          event: event,
          event_type: detect_event_type(event)
        }
      end

      Array(entry["changes"]).each do |change|
        events << normalize_change_event(change)
      end

      events.compact
    end

    def normalize_change_event(change)
      field = change["field"].to_s
      value = change["value"] || {}

      if field == "messages"
        event = normalize_message_change(value)
        return {
          field: field,
          change: change,
          event: event,
          event_type: detect_event_type(event)
        }
      end

      if field == "comments"
        event = {
          "from" => value["from"],
          "media" => value["media"],
          "comment" => value
        }.compact

        return {
          field: field,
          change: change,
          event: event,
          event_type: "comment"
        }
      end

      event = value.is_a?(Hash) ? value : { "value" => value }
      {
        field: field.presence || "unknown",
        change: change,
        event: event,
        event_type: field.presence || "unknown"
      }
    end

    def normalize_message_change(value)
      event = value.slice("sender", "recipient", "timestamp", "message", "reaction", "postback", "read", "message_edit").compact
      return event if event["message"].present? || event["reaction"].present? || event["read"].present? || event["postback"].present? || event["message_edit"].present?

      event["message"] = {
        "mid" => value["mid"],
        "text" => value["text"],
        "attachments" => value["attachments"]
      }.compact
      event
    end

    def detect_event_type(event)
      return "message" if event["message"].present?
      return "reaction" if event["reaction"].present?
      return "postback" if event["postback"].present?
      return "read" if event["read"].present?
      return "message_edit" if event["message_edit"].present?
      return "comment" if event["comment"].present?

      "unknown"
    end

    def detect_message_id(event)
      event.dig("message", "mid").presence ||
        event.dig("message", "id").presence ||
        event.dig("comment", "id").presence ||
        event.dig("reaction", "mid").presence ||
        event.dig("read", "mid").presence ||
        event.dig("postback", "mid").presence ||
        event.dig("message_edit", "mid").presence
    end

    def secure_compare_verify_token(candidate)
      expected = ENV["META_WEBHOOK_VERIFY_TOKEN"].to_s
      return false if expected.blank? || candidate.blank?
      return false unless expected.bytesize == candidate.to_s.bytesize

      ActiveSupport::SecurityUtils.secure_compare(expected, candidate.to_s)
    end

    def valid_signature?(raw_body)
      app_secret = ENV["META_APP_SECRET"].to_s
      signature = request.headers["X-Hub-Signature-256"].to_s
      return true if app_secret.blank? || signature.blank?

      expected = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", app_secret, raw_body)
      return false unless expected.bytesize == signature.bytesize

      ActiveSupport::SecurityUtils.secure_compare(expected, signature)
    end

    def enforce_signature?
      return ActiveModel::Type::Boolean.new.cast(ENV["META_ENFORCE_WEBHOOK_SIGNATURE"]) if ENV.key?("META_ENFORCE_WEBHOOK_SIGNATURE")

      Rails.env.production?
    end
  end
end
