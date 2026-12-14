module Comments
  class Sender
    def initialize(account:)
      @account = account
    end

    def call(comment_id:, reply_text:, comment: nil, media_id: nil, parent_comment_id: nil)
      policy = Messaging::OutboundPolicy.new(
        channel: "instagram_comment",
        comment: comment,
        instagram_account: account,
        media_id: media_id,
        parent_comment_id: parent_comment_id || comment_id,
        reply_text: reply_text
      )
      if policy.blocked?
        Rails.logger.warn("instagram_comment.outbound_blocked comment_id=#{comment_id} reason=#{policy.blocking_reason}")
        raise Messaging::OutboundPolicy::BlockedError, policy.blocking_reason
      end

      unless live_send?
        Rails.logger.info("instagram_comment.dry_run comment_id=#{comment_id}")
        raise Messaging::OutboundPolicy::BlockedError, "dry_run"
      end

      client.post("/#{comment_id}/replies", body: { message: reply_text.to_s })
    end

    private

    attr_reader :account

    def live_send?
      Policy::Resolve.new.messaging_policy.data.fetch("default_send_mode") == "live"
    end

    def client
      @client ||= MetaGraph::Client.new(access_token: account.access_token)
    end
  end
end
