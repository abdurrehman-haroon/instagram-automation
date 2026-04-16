module Workflow
  module Checkpoints
    class FlowResolver
    def initialize(account:)
      @account = account
    end

    def call
      flow = account.active_checkpoint_flow || account.instagram_account_checkpoint_flows.order(is_active: :desc, updated_at: :desc).first
      raise_missing_flow! unless flow

      {
        "name" => flow.name,
        "slug" => flow.slug,
        "checkpoints" => flow.definition.fetch("checkpoints")
      }
    end

    private

    attr_reader :account

    def raise_missing_flow!
      raise(
        "No InstagramAccountCheckpointFlow is configured. "\
        "Run db:seed to create #{InstagramAccountCheckpointFlow::DEFAULT_SLUG}."
      )
    end
    end
  end
end
