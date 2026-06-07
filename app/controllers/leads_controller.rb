class LeadsController < ApplicationController
  def index
    @leads = InstagramConversation
      .with_customer
      .left_joins(instagram_contact: :instagram_comments)
      .select("instagram_conversations.*, COUNT(instagram_comments.id) AS linked_comments_count")
      .group("instagram_conversations.id")
      .ordered_by_last_message
      .limit(200)
  end
end
