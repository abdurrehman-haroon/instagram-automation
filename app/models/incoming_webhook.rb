class IncomingWebhook < ApplicationRecord
  include HasExternalLogPayload

  scope :recent_first, -> { order(received_at: :desc, created_at: :desc) }

  def dm?
    event_type == "message"
  end

  def summary
    return payload.dig("event", "message", "text") if payload.dig("event", "message", "text").present?
    return payload.dig("event", "comment", "text") if payload.dig("event", "comment", "text").present?
    return payload.dig("message", "text") if payload.dig("message", "text").present?
    return payload.keys.join(", ") if payload.is_a?(Hash)

    payload.to_s
  end
end
