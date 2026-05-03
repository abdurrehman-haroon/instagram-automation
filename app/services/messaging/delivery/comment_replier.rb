module Messaging
  module Delivery
    class CommentReplier
      def initialize(account:)
        @account = account
      end

      def call(comment_id:, reply_text:)
        client.post("/#{comment_id}/replies", body: { message: reply_text.to_s })
      end

      private

      attr_reader :account

      def client
        @client ||= MetaGraph::Client.new(access_token: account.access_token)
      end
    end
  end
end

