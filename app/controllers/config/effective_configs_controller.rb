module Config
  class EffectiveConfigsController < ApplicationController
    def show
      resolver = Policy::Resolve.new

      @effective_config = {
        prompt_profile: resolver.prompt_profile(key: "default"),
        messaging_policy: resolver.messaging_policy(key: "default")
      }
    end
  end
end
