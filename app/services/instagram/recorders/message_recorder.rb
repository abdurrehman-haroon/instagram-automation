module Instagram
  module Recorders
    class MessageRecorder
      def initialize(account: InstagramAccount.singleton)
        @account = account
        @policy_resolver = Instagram::Policies::PolicyResolver.new
      end

      def record_incoming!(event:, entry:, payload:, incoming_webhook: nil)
        incoming_recorder.call(
          event: event,
          entry: entry,
          payload: payload,
          incoming_webhook: incoming_webhook
        )
      end

      def record_echo_outgoing!(event:, entry:, payload:, incoming_webhook: nil)
        echo_recorder.call(
          event: event,
          entry: entry,
          payload: payload,
          incoming_webhook: incoming_webhook
        )
      end

      def record_outgoing!(recipient_id:, response_payload:, content: nil, in_reply_to_platform_message_id: nil, role: :assistant, status_slug: "message_sent", disposition_slug: nil, llm_metadata: {}, sent_at: Time.current, incoming_webhook: nil)
        outgoing_recorder.call(
          recipient_id: recipient_id,
          response_payload: response_payload,
          content: content,
          in_reply_to_platform_message_id: in_reply_to_platform_message_id,
          role: role,
          status_slug: status_slug,
          disposition_slug: disposition_slug,
          llm_metadata: llm_metadata,
          sent_at: sent_at,
          incoming_webhook: incoming_webhook
        )
      end

      private

      attr_reader :account, :policy_resolver

      def incoming_recorder
        @incoming_recorder ||= Instagram::Recorders::IncomingRecorder.new(
          account: account,
          policy_resolver: policy_resolver
        )
      end

      def outgoing_recorder
        @outgoing_recorder ||= Instagram::Recorders::OutgoingRecorder.new(
          account: account,
          policy_resolver: policy_resolver
        )
      end

      def echo_recorder
        @echo_recorder ||= Instagram::Recorders::EchoRecorder.new(
          account: account,
          policy_resolver: policy_resolver
        )
      end
    end
  end
end
