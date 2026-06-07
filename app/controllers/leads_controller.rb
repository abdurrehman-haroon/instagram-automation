class LeadsController < ApplicationController
  def index
    @leads = InstagramConversation
      .with_customer
      .left_joins(instagram_contact: :instagram_comments)
      .select("instagram_conversations.*, COUNT(instagram_comments.id) AS linked_comments_count")
      .group("instagram_conversations.id")
      .ordered_by_last_message
      .limit(200)
    contact_ids = @leads.map(&:instagram_contact_id)
    @recent_comments_by_contact_id = InstagramComment
      .with_relations
      .where(instagram_contact_id: contact_ids)
      .recent_first
      .group_by(&:instagram_contact_id)
      .transform_values { |comments| comments.first(5) }
  end
end
