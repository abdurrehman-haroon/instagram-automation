module Instagram
  # In-stock posts list each item with its colour, size and price in the caption (Instagram::PostCaption). When a
  # customer shares one of our posts, the AI gets one line per item so it can answer "price?" straight away.
  # Instagram only returns captions of the account's own media, so another shop's post never gives a price.
  class OwnPostDetails
    MAX_POSTS = 3
    CACHE_TTL = 6.hours

    def initialize(account:)
      @account = account
    end

    # One line per priced item in the shared posts, such as "ZARA - Ribbed knit sweater | Size: M | Price: Rs 8,700".
    def call(shared_content)
      Array(shared_content)
        .select { |item| item["content_type"] == "post" && item["media_id"].present? }
        .first(MAX_POSTS)
        .flat_map { |item| details_from(caption_for(item["media_id"])) }
    end

    def details_from(caption)
      PostCaption.products(caption).map { |product| [ product.name, *product.lines ].compact.join(" | ").truncate(250) }
    end

    private

    attr_reader :account

    def caption_for(media_id)
      return if account.access_token.blank?

      Rails.cache.fetch("instagram/own_post_caption/#{media_id}", expires_in: CACHE_TTL) { fetch_caption(media_id) }
    rescue MetaGraph::Error => e
      # Someone else's post, a deleted one, or Instagram is down: answer without the details.
      Rails.logger.info("instagram.own_post_details.skipped media_id=#{media_id} error=#{e.message.truncate(120)}")
      nil
    end

    # Its own method so tests and the eval chats can give captions without Instagram (test_helper.rb, script/dm_eval.rb).
    def fetch_caption(media_id)
      MetaGraph::Client.new(access_token: account.access_token).get("/#{media_id}", query: { fields: "caption" })["caption"].to_s
    end
  end
end
