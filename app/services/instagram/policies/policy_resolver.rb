module Instagram
  module Policies
    class PolicyResolver
      ResolvedConfig = Struct.new(:key, :version, :source, :data, :mode, keyword_init: true)

      def prompt_profile(key: "default")
        record = PromptProfile.active.where(key: key).order(updated_at: :desc, id: :desc).first
        return resolved_from_record(record: record, data: record.effective_profile) if record

        ResolvedConfig.new(
          key: key,
          version: 0,
          source: "defaults",
          data: PromptProfile::DEFAULT_PROFILE.deep_dup,
          mode: nil
        )
      end

      def conversation_policy(flow_slug:, key: "default")
        relation = ConversationPolicy.active.where(key: key).order(updated_at: :desc, id: :desc)
        record = relation.where(flow_slug: flow_slug).first || relation.where(flow_slug: nil).first
        return resolved_from_record(record: record, data: record.effective_policy, mode: record.mode) if record

        ResolvedConfig.new(
          key: key,
          version: 0,
          source: "defaults",
          data: ConversationPolicy::DEFAULT_POLICY.deep_dup,
          mode: "hybrid_soft_gate"
        )
      end

      def messaging_policy(key: "default")
        record = MessagingPolicy.active.where(key: key).order(updated_at: :desc, id: :desc).first
        return resolved_from_record(record: record, data: record.effective_policy) if record

        env_fallback = {
          "coalesce_seconds" => ENV.fetch("INSTAGRAM_AI_EVENT_COALESCE_SECONDS", MessagingPolicy::DEFAULT_POLICY.fetch("coalesce_seconds").to_s).to_f,
          "default_send_mode" => ActiveModel::Type::Boolean.new.cast(ENV.fetch("INSTAGRAM_SEND_REPLIES", "true")) ? "live" : "dry_run"
        }
        data = MessagingPolicy.new(policy: env_fallback).effective_policy

        ResolvedConfig.new(
          key: key,
          version: 0,
          source: "env_fallback",
          data: data,
          mode: nil
        )
      end

      private

      def resolved_from_record(record:, data:, mode: nil)
        ResolvedConfig.new(
          key: record.key,
          version: record.version,
          source: "db",
          data: data,
          mode: mode
        )
      end
    end
  end
end
