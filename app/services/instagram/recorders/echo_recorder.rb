module Instagram
  module Recorders
    class EchoRecorder < BaseRecorder
      def call(event:, entry:, payload:, incoming_webhook: nil)
        return unless account.connected?

        recipient_id = event.dig("recipient", "id").to_s
        return if recipient_id.blank?

        Instagram::Recorders::OutgoingRecorder.new(
          account: account,
          policy_resolver: policy_resolver
        ).call(
          recipient_id: recipient_id,
          response_payload: {
            "message_id" => event.dig("message", "mid"),
            "entry" => entry,
            "event" => event,
            "message" => event["message"]
          }.compact,
          content: event.dig("message", "text"),
          role: :human,
          status_slug: "message_sent",
          llm_metadata: { "echo_message" => true },
          sent_at: parse_timestamp(event["timestamp"]),
          incoming_webhook: incoming_webhook
        )
      end
    end
  end
end
