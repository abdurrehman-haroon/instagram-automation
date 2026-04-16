module Messaging
  module Recorders
    class BaseRecorder
      def initialize(account:, policy_resolver:)
        @account = account
        @policy_resolver = policy_resolver
      end

      private

      attr_reader :account, :policy_resolver

      def upsert_contact!(sender_id:, timestamp:, payload:)
        InstagramContact.find_or_initialize_by(ig_scoped_user_id: sender_id).tap do |contact|
          contact.last_seen_at = [contact.last_seen_at, timestamp].compact.max
          contact.payload = (contact.payload || {}).merge(payload)
          contact.save!
        end
      end

      def upsert_conversation!(contact:, entry:, payload:, timestamp:)
        InstagramConversation.find_or_initialize_by(instagram_contact: contact).tap do |conversation|
          conversation.platform_conversation_id ||= entry&.fetch("id", nil).to_s.presence
          conversation.started_at ||= timestamp || Time.current
          conversation.last_message_at = [conversation.last_message_at, timestamp].compact.max || Time.current
          conversation.payload = payload if conversation.payload.blank? || conversation.payload == {}
          conversation.save!
        end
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

      def upsert_llm_metadata!(message:, payload:)
        return if payload.blank?
        return unless messaging_policy.data.fetch("record_llm_metadata")

        record = message.instagram_message_llm_metadata || message.build_instagram_message_llm_metadata
        record.payload = payload
        record.save!
      end

      def messaging_policy
        @messaging_policy ||= policy_resolver.messaging_policy
      end

      def status_for_slug!(slug)
        InstagramMessage.status_by_slug!(slug)
      end

      def disposition_for_status(status:, slug:)
        if slug.present?
          return status.dispositions.active.find_by!(slug: slug)
        end

        return nil unless status.requires_disposition?

        status.dispositions.active.first
      end
    end
  end
end
