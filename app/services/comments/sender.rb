module Comments
  # Posts the public reply under a comment. In dry run nothing is posted and it returns nil.
  class Sender
    def initialize(account:)
      @account = account
    end

    def call(comment_id:, reply_text:)
      return unless DmSetting.current.send_replies?

      MetaGraph::Client.new(access_token: account.access_token).post("/#{comment_id}/replies", body: { message: reply_text })
    end

    private

    attr_reader :account
  end
end
