module Instagram
  class Publisher
    class Error < StandardError; end

    def initialize(account: InstagramAccount.singleton)
      @account = account
      @client = MetaGraph::Client.new(access_token: account.access_token)
    end

    def publish_image!(image_url:, caption: nil)
      raise Error, "Instagram account is not connected" unless account.connected?

      container = client.post("/#{account.ig_user_id}/media", body: {
        image_url: image_url,
        caption: caption
      }.compact)

      creation_id = container.fetch("id")

      client.post("/#{account.ig_user_id}/media_publish", body: { creation_id: creation_id })
    rescue MetaGraph::Error => e
      raise Error, e.message
    end

    private

    attr_reader :account, :client
  end
end
