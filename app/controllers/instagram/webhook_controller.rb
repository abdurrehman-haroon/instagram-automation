require "json"
require "openssl"

module Instagram
  class WebhookController < ActionController::Base
    SOURCE = "meta_instagram".freeze
    DEFAULT_OBJECT_TYPE = "instagram".freeze
    MESSAGE_EVENT_TYPE = "message".freeze

    skip_forgery_protection

    def verify
      expected_token = ENV["META_WEBHOOK_VERIFY_TOKEN"].to_s
      token = params["hub.verify_token"].to_s
      token_valid = expected_token.present? && ActiveSupport::SecurityUtils.secure_compare(expected_token, token)
      unless params["hub.mode"] == "subscribe" && token_valid
        render plain: "Forbidden", status: :forbidden and return
      end

      render plain: params["hub.challenge"].to_s
    end

    def receive
      raw_body = raw_request_body
      unless valid_signature?(raw_body)
        Rails.logger.warn("Instagram webhook rejected due to invalid signature")
        render plain: "Invalid signature", status: :unauthorized and return
      end

      payload = JSON.parse(raw_body)
      Rails.logger.info("instagram_webhook.received object=#{payload['object']} entries=#{Array(payload['entry']).size}")
      Array(payload["entry"]).each { |entry| persist_entry_events!(payload: payload, entry: entry) }
      render plain: "EVENT_RECEIVED"
    rescue JSON::ParserError
      render plain: "Invalid JSON", status: :bad_request
    rescue StandardError => e
      Rails.logger.error("Instagram webhook error: #{e.class}: #{e.message}")
      render plain: "Webhook error", status: :internal_server_error
    end

    private

    def raw_request_body
      input = request.env["rack.input"]
      input.rewind if input.respond_to?(:rewind)
      body = input.read.to_s
      input.rewind if input.respond_to?(:rewind)
      body.b
    end

    def persist_entry_events!(payload:, entry:)
      normalized_events = normalize_entry_events(entry)

      if normalized_events.empty?
        create_unknown_webhook!(payload: payload, entry: entry)
        return
      end

      normalized_events.each do |normalized|
        webhook = create_normalized_webhook!(
          payload: payload,
          entry: entry,
          normalized: normalized
        )
        enqueue_message_event!(webhook: webhook, event_type: normalized.fetch(:event_type))
      end
    end

    def create_unknown_webhook!(payload:, entry:)
      IncomingWebhook.create!(
        webhook_base_attributes(payload: payload, entry: entry).merge(
          event_type: "unknown",
          payload: { entry: entry, payload: payload }
        )
      )
    end

    def create_normalized_webhook!(payload:, entry:, normalized:)
      event = normalized.fetch(:event)

      IncomingWebhook.create!(
        webhook_base_attributes(payload: payload, entry: entry).merge(
          event_type: normalized.fetch(:event_type),
          sender_id: event.dig("sender", "id").to_s.presence || event.dig("from", "id").to_s.presence,
          recipient_id: event.dig("recipient", "id").to_s.presence,
          message_id: detect_message_id(event),
          payload: {
            entry: entry,
            field: normalized[:field],
            change: normalized[:change],
            event: event,
            payload: payload
          }.compact
        )
      )
    end

    def enqueue_message_event!(webhook:, event_type:)
      case event_type
      when MESSAGE_EVENT_TYPE, "postback"
        Instagram::ProcessIncomingMessageJob.perform_later(webhook.id)
      when "comment"
        Instagram::ProcessIncomingCommentJob.perform_later(webhook.id)
      when "reaction"
        Instagram::ProcessReactionJob.perform_later(webhook.id)
      else
        return
      end

      Rails.logger.info("instagram_webhook.enqueued webhook_id=#{webhook.id} event_type=#{event_type} message_id=#{webhook.message_id}")
    end

    def webhook_base_attributes(payload:, entry:)
      {
        source: SOURCE,
        object_type: payload["object"].presence || DEFAULT_OBJECT_TYPE,
        entry_id: entry["id"].to_s.presence,
        received_at: Time.current
      }
    end

    def normalize_entry_events(entry)
      messaging_events = Array(entry["messaging"]).map do |event|
        {
          field: "messaging",
          event: event,
          event_type: detect_event_type(event)
        }
      end

      change_events = Array(entry["changes"]).filter_map do |change|
        normalize_change_event(change)
      end

      messaging_events + change_events
    end

    def normalize_change_event(change)
      field = change["field"].to_s
      value = change["value"] || {}

      case field
      when "messages"
        event = normalize_message_change(value)
        {
          field: field,
          change: change,
          event: event,
          event_type: detect_event_type(event)
        }
      when "comments"
        # Meta's docs show the ID under either name.
        value = value.merge("id" => value["id"].presence || value["comment_id"]).compact
        event = {
          "from" => value["from"],
          "media" => value["media"],
          "comment" => value
        }.compact

        {
          field: field,
          change: change,
          event: event,
          event_type: "comment"
        }
      else
        event = value.is_a?(Hash) ? value : { "value" => value }
        {
          field: field.presence || "unknown",
          change: change,
          event: event,
          event_type: field.presence || "unknown"
        }
      end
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

    # Meta signs the body with the app secret: SHA-256 in X-Hub-Signature-256, and SHA-1 in X-Hub-Signature.
    def valid_signature?(raw_body)
      signatures = { "sha256" => request.headers["X-Hub-Signature-256"], "sha1" => request.headers["X-Hub-Signature"] }.compact_blank
      secrets = [ ENV["META_WEBHOOK_APP_SECRET"], ENV["META_APP_SECRET"] ].filter_map { |secret| secret.to_s.strip.presence }.uniq
      if signatures.empty? || secrets.empty?
        Rails.logger.warn("instagram_webhook.signature_missing header=#{signatures.any?} secrets=#{secrets.any?}")
        return false
      end

      valid = signatures.any? do |algorithm, signature|
        secrets.any? do |secret|
          expected = "#{algorithm}=#{OpenSSL::HMAC.hexdigest(algorithm.upcase, secret.b, raw_body)}"
          ActiveSupport::SecurityUtils.secure_compare(expected, signature.strip)
        end
      end
      Rails.logger.warn("instagram_webhook.signature_invalid raw_body_bytes=#{raw_body.bytesize}") unless valid
      valid
    end
  end
end
