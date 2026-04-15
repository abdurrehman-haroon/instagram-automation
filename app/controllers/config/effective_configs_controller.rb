module Config
  class EffectiveConfigsController < ApplicationController
    def show
      resolver = Instagram::Policies::PolicyResolver.new
      flow_slug = params[:flow_slug].presence || InstagramAccountCheckpointFlow::DEFAULT_SLUG

      @effective_config = {
        flow_slug: flow_slug,
        prompt_profile: resolver.prompt_profile(key: "default"),
        conversation_policy: resolver.conversation_policy(flow_slug: flow_slug, key: "default"),
        messaging_policy: resolver.messaging_policy(key: "default")
      }
    end
  end
end
