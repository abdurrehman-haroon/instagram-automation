module Instagram
  # Finds a broken or expiring Meta connection before customers do.
  class CheckConnectionJob < ApplicationJob
    queue_as :default

    def perform
      account = InstagramAccount.singleton
      return unless account.connected?

      [ account.access_token, account.page_access_token ].compact_blank.uniq.each do |token|
        MetaGraph::Client.new(access_token: token).get("/me", query: { fields: "id" })
      end
      account.update_columns(connection_error: nil)
      Alerts::Team.new(account: account).connection_expiring(account.token_expires_at) if account.token_expiring_soon?
    rescue MetaGraph::Error => e
      raise unless e.token?

      Alerts::Team.new(account: account).connection_lost(e.message)
    end
  end
end
