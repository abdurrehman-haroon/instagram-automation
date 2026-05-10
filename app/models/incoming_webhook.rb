class IncomingWebhook < ApplicationRecord
  include HasExternalLogPayload

  scope :recent_first, -> { order(received_at: :desc, created_at: :desc) }

  def dm?
    event_type == "message"
  end

  def event
    payload["event"].is_a?(Hash) ? payload["event"] : {}
  end

  def entry_payload
    payload["entry"].is_a?(Hash) ? payload["entry"] : {}
  end

  def message_payload
    event["message"].is_a?(Hash) ? event["message"] : {}
  end

  def comment_payload
    event["comment"].is_a?(Hash) ? event["comment"] : {}
  end

  def message_event?
    event_type == "message"
  end

  def comment_event?
    event_type == "comment"
  end

  def platform_event_id
    message_payload["mid"].presence ||
      message_payload["id"].presence ||
      comment_payload["id"].presence ||
      message_id.presence
  end

  def summary
    return payload.dig("event", "message", "text") if payload.dig("event", "message", "text").present?
    return payload.dig("event", "comment", "text") if payload.dig("event", "comment", "text").present?
    return payload.dig("message", "text") if payload.dig("message", "text").present?
    return payload.keys.join(", ") if payload.is_a?(Hash)

    payload.to_s
  end
end
