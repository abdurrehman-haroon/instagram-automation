module Admin
  class InstagramCommentsController < BaseController
    def index
      @roles = InstagramComment.roles.keys
      @statuses = InstagramComment.all_statuses

      @instagram_comments = InstagramComment.with_relations
      @instagram_comments = @instagram_comments.by_role(params[:role]) if @roles.include?(params[:role])
      @instagram_comments = @instagram_comments.where(status_id: params[:status_id]) if params[:status_id].present?

      if params[:q].present?
        query = "%#{params[:q].strip}%"
        @instagram_comments = @instagram_comments.where(
          "instagram_comments.comment_id ILIKE :q OR " \
            "instagram_comments.platform_comment_id ILIKE :q OR " \
            "instagram_comments.reply_text ILIKE :q OR " \
            "instagram_comments.comment_text ILIKE :q OR " \
            "instagram_comments.commenter_username ILIKE :q OR " \
            "instagram_comments.media_id ILIKE :q OR " \
            "instagram_comments.parent_comment_id ILIKE :q OR " \
            "instagram_comments.commenter_id ILIKE :q",
          q: query
        )
      end

      if params[:sender_id].present?
        @instagram_comments = @instagram_comments.where(commenter_id: params[:sender_id])
      end

      @instagram_comments = @instagram_comments.recent_first.limit(300)
    end

    def show
      @instagram_comment = InstagramComment.with_relations.find(params[:id])
    end
  end
end
