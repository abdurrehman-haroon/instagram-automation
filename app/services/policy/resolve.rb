module Policy
  class Resolve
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

    def messaging_policy(key: "default")
      record = MessagingPolicy.active.where(key: key).order(updated_at: :desc, id: :desc).first
      return resolved_from_record(record: record, data: with_sending_switch(record.effective_policy)) if record

      env_fallback = {
        "coalesce_seconds" => ENV.fetch("INSTAGRAM_AI_EVENT_COALESCE_SECONDS", MessagingPolicy::DEFAULT_POLICY.fetch("coalesce_seconds").to_s).to_f
      }
      data = with_sending_switch(MessagingPolicy.new(policy: env_fallback).effective_policy)

      ResolvedConfig.new(
        key: key,
        version: 0,
        source: "env_fallback",
        data: data,
        mode: nil
      )
    end

    private

    # INSTAGRAM_SEND_REPLIES=false stops all sending, whatever the saved policy says.
    def with_sending_switch(data)
      return data if ActiveModel::Type::Boolean.new.cast(ENV["INSTAGRAM_SEND_REPLIES"].presence || "true")

      data.merge("default_send_mode" => "dry_run")
    end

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
