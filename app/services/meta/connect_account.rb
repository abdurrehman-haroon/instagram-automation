module Meta
  # Connects the Instagram account a Unified Login token gives access to, and subscribes it to webhooks.
  # The token comes from the login flow, or is created in the Meta dashboard and pasted in Instagram Settings.
  class ConnectAccount
    class Error < StandardError; end

    def initialize(access_token:, expires_in: nil)
      @access_token = access_token
      @expires_in = expires_in
      @client = MetaGraph::Client.new(access_token: access_token)
    end

    # Returns whether Meta accepted the webhook subscription. Nothing is saved if the token is unusable.
    def call
      ig_user_id = resolve_instagram_account_id
      account = InstagramAccount.singleton
      account.assign_attributes(
        ig_user_id: ig_user_id,
        meta_user_id: lookup_meta_user_id,
        access_token: access_token,
        # Meta only tells us when a login token expires. CheckConnectionJob notices any token that stops working.
        token_expires_at: expires_in.present? ? Time.current + expires_in.to_i.seconds : nil,
        # Left over from the old Facebook Login connection.
        facebook_page_id: nil,
        page_access_token: nil,
        connection_error: nil,
        connection_alerted_at: nil
      )
      account.save!(validate: false)
      subscribe_to_webhooks(ig_user_id)
    end

    private

    attr_reader :access_token, :client, :expires_in

    def resolve_instagram_account_id
      response = client.get("/me/assigned_instagram_accounts", query: { fields: "id,username" })
      ids = Array(response["data"]).map { |item| item["id"].to_s }.compact_blank
      raise Error, "No Instagram account was shared with the app. Connect again and choose your Instagram account." if ids.empty?

      # This app runs one account. Prefer the one already connected when several are shared.
      current_id = InstagramAccount.singleton.ig_user_id
      return current_id if ids.include?(current_id)
      raise Error, "More than one Instagram account was shared. Connect again and choose only one." if ids.many?

      ids.first
    end

    # Kept so a data deletion request from Meta can be matched to this connection.
    def lookup_meta_user_id
      client.get("/me", query: { fields: "id" })["id"].to_s.presence
    rescue MetaGraph::Error => e
      Rails.logger.warn("meta_connect.user_lookup_failed error=#{e.message}")
      nil
    end

    def subscribe_to_webhooks(ig_user_id)
      client.post("/#{ig_user_id}/subscribed_apps", body: { subscribed_fields: InstagramAccount::WEBHOOK_FIELDS.join(",") })
      true
    rescue MetaGraph::Error => e
      Rails.logger.error("meta_connect.webhook_subscription_failed error=#{e.message}")
      false
    end
  end
end
