module Instagram
  # Keeps the customer's latest reaction on the message it belongs to. Reactions never trigger a reply.
  class ProcessReactionJob < ApplicationJob
    queue_as :default

    def perform(incoming_webhook_id)
      reaction = IncomingWebhook.find_by(id: incoming_webhook_id)&.event&.dig("reaction")
      return unless reaction.is_a?(Hash) && reaction["mid"].present?

      # Removing a reaction clears it.
      emoji = nil
      emoji = reaction["emoji"].presence || reaction["reaction"].presence if reaction["action"] != "unreact"
      InstagramMessage.find_by(platform_message_id: reaction["mid"])&.update!(reaction: emoji)
    end
  end
end
