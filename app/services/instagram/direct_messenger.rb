module Instagram
  class DirectMessenger
    DEFAULT_REPLY_TEXT = "Good morning!".freeze

    def initialize(account: InstagramAccount.singleton)
      @account = account
    end

    def send_text_message!(recipient_id:, text: nil)
      raise ArgumentError, "Instagram account is not connected" unless account.connected?

      client.post_json(messaging_path, body: {
        recipient: { id: recipient_id },
        message: { text: text.presence || default_reply_text },
        messaging_type: "RESPONSE"
      })
    end

    private

    attr_reader :account

    def client
      @client ||= MetaGraph::Client.new(access_token: messaging_access_token)
    end

    def messaging_path
      return "/me/messages" if facebook_login_mode?

      "/#{account.ig_user_id}/messages"
    end

    def messaging_access_token
      return account.access_token unless facebook_login_mode?
      if account.has_attribute?(:page_access_token) && account[:page_access_token].present?
        return account[:page_access_token]
      end
      return ENV.fetch("META_PAGE_ACCESS_TOKEN") if ENV["META_PAGE_ACCESS_TOKEN"].present?

      page_access_token_from_graph
    end

    def page_access_token_from_graph
      response = MetaGraph::Client.new(access_token: account.access_token).get("/me/accounts")
      pages = Array(response["data"])
      page = if ENV["FACEBOOK_PAGE_ID"].present?
        pages.find { |p| p["id"].to_s == ENV["FACEBOOK_PAGE_ID"].to_s }
      else
        pages.find { |p| Array(p["tasks"]).include?("MESSAGING") } || pages.first
      end

      token = page&.dig("access_token").to_s
      raise MetaGraph::Error, "Could not resolve Page access token for messaging" if token.blank?

      persist_page_context!(page: page, token: token)
      token
    end

    def facebook_login_mode?
      ENV.fetch("META_LOGIN_MODE", "facebook_login") == "facebook_login"
    end

    def default_reply_text
      ENV.fetch("INSTAGRAM_DM_AUTO_REPLY_TEXT", DEFAULT_REPLY_TEXT)
    end

    def persist_page_context!(page:, token:)
      return unless account.persisted?

      updates = {}
      if account.has_attribute?(:facebook_page_id) && account[:facebook_page_id].blank? && page["id"].present?
        updates[:facebook_page_id] = page["id"].to_s
      end
      if account.has_attribute?(:page_access_token) && account[:page_access_token].blank?
        updates[:page_access_token] = token
      end
      return if updates.empty?

      account.update_columns(updates)
    rescue StandardError
      nil
    end
  end
end
