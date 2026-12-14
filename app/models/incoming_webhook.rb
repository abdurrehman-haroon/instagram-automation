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
    return event["message"] if event["message"].is_a?(Hash)
    return postback_as_message if event["postback"].is_a?(Hash)

    {}
  end

  def comment_payload
    event["comment"].is_a?(Hash) ? event["comment"] : {}
  end

  def message_event?
    event_type.in?(%w[message postback])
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

  private

  # A tapped button means the same as typing its label.
  def postback_as_message
    postback = event["postback"]
    {
      "mid" => postback["mid"].presence || "postback-#{id}",
      "text" => postback["title"].presence || postback["payload"],
      "quick_reply" => { "payload" => postback["payload"] }
    }
  end
end
