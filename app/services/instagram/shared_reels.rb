module Instagram
  # Instagram says which reel a customer shared, but not whose it is. A reel of ours is found in our own media by its link
  # and is then treated like any post of ours. Another page's reel stays a "reel", so it never counts as in stock.
  class SharedReels
    MAX_PAGES = 5
    PER_PAGE = 100
    # Short, because customers share new reels most.
    CACHE_TTL = 10.minutes
    CODE = %r{instagram\.com/(?:reels?|p|tv)/([\w-]+)}

    def initialize(account:)
      @account = account
    end

    def call(shared_content)
      Array(shared_content).map do |item|
        next item unless item["content_type"] == "reel"

        code = code_in(item["asset_url"])
        own_id = own_media[code] if code && own_media
        next item.merge("content_type" => "post", "media_id" => own_id) if own_id

        # "unknown" when Instagram couldn't be asked, or when it may be an older reel of ours than the ones we read.
        all_read = own_media && own_media.size < MAX_PAGES * PER_PAGE
        item.merge("owner" => all_read && code ? "other" : "unknown")
      end
    end

    private

    attr_reader :account

    # The IDs of our posts and reels by the code in their link, or nil when Instagram is down.
    def own_media
      return @own_media if defined?(@own_media)

      @own_media = Rails.cache.fetch("instagram/own_media_codes/#{account.ig_user_id}", expires_in: CACHE_TTL) { fetch_media.to_h { |media| [ code_in(media["permalink"]), media["id"] ] } }
    rescue MetaGraph::Error => e
      Rails.logger.info("instagram.shared_reels.skipped error=#{e.message.truncate(120)}")
      @own_media = nil
    end

    def code_in(url)
      url.to_s[CODE, 1]
    end

    # Its own method so tests and the eval chats never ask Instagram.
    def fetch_media
      client = MetaGraph::Client.new(access_token: account.access_token)
      media = []
      after = nil
      MAX_PAGES.times do
        page = client.get("/#{account.ig_user_id}/media", query: { fields: "id,permalink", limit: PER_PAGE, after: after }.compact)
        media.concat(Array(page["data"]))
        after = page.dig("paging", "cursors", "after")
        break if after.nil? || page.dig("paging", "next").nil?
      end
      media
    end
  end
end
