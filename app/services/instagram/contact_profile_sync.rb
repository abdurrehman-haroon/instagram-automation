module Instagram
  class ContactProfileSync
    PROFILE_FIELDS = "id,name".freeze

    def initialize(account: InstagramAccount.singleton, client_factory: MetaGraph::Client)
      @account = account
      @client_factory = client_factory
    end

    def call(contact)
      return :skipped unless account&.connected?
      return :skipped if contact.blank? || contact.ig_scoped_user_id.blank?
      return :skipped if access_token.blank?

      profile = client.get("/#{contact.ig_scoped_user_id}", query: { fields: PROFILE_FIELDS })
      profile_data = profile.is_a?(Hash) ? profile : {}
      return :skipped if profile_data.blank?

      contact.name = profile_data["name"].to_s.strip.presence || contact.name
      contact.payload = contact.payload.deep_merge("profile_lookup" => profile_data)
      contact.save!
      :synced
    rescue MetaGraph::Error => e
      Rails.logger.warn("instagram_contact_profile_sync.failed contact_id=#{contact&.id} error=#{e.message}")
      :failed
    end

    private

    attr_reader :account, :client_factory

    def access_token
      account.page_access_token.presence || account.access_token
    end

    def client
      @client ||= client_factory.new(access_token: access_token)
    end
  end
end
