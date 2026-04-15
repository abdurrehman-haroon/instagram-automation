module Api
  module Config
    class EffectiveController < ApplicationController
      allow_browser versions: :all
      skip_forgery_protection

      def show
        resolver = Instagram::Policies::PolicyResolver.new
        prompt_profile = resolver.prompt_profile(key: params[:prompt_profile_key].presence || "default")
        conversation_policy = resolver.conversation_policy(
          flow_slug: params[:flow_slug].presence,
          key: params[:conversation_policy_key].presence || "default"
        )
        messaging_policy = resolver.messaging_policy(key: params[:messaging_policy_key].presence || "default")

        render_success_response(
          data: {
            effective_config: {
              prompt_profile: serialize_resolved(prompt_profile),
              conversation_policy: serialize_resolved(conversation_policy),
              messaging_policy: serialize_resolved(messaging_policy)
            }
          }
        )
      end

      private

      def serialize_resolved(resolved)
        {
          key: resolved.key,
          version: resolved.version,
          source: resolved.source,
          mode: resolved.mode,
          data: resolved.data
        }
      end
    end
  end
end
