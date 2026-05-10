module Messaging
  class OutboundPolicy
    class BlockedError < StandardError
      attr_reader :blocking_reason

      def initialize(blocking_reason)
        @blocking_reason = blocking_reason
        super(blocking_reason.to_s)
      end
    end

    attr_reader :channel, :blocking_reason

    def initialize(channel:, conversation: nil, comment: nil, instagram_account: InstagramAccount.singleton, recipient_id: nil, media_id: nil, parent_comment_id: nil, reply_text: nil, automated: true)
      @channel = channel.to_s
      @conversation = conversation
      @comment = comment
      @instagram_account = instagram_account
      @recipient_id = recipient_id
      @media_id = media_id
      @parent_comment_id = parent_comment_id
      @reply_text = reply_text
      @automated = automated
      @blocking_reason = resolve_blocking_reason
    end

    def allowed?
      blocking_reason.blank?
    end

    def blocked?
      !allowed?
    end

    private

    attr_reader :automated, :comment, :conversation, :instagram_account, :media_id, :parent_comment_id, :recipient_id, :reply_text

    def resolve_blocking_reason
      case channel
      when "instagram_dm"
        dm_blocking_reason
      when "instagram_comment"
        comment_blocking_reason
      else
        "unsupported_channel"
      end
    end

    def dm_blocking_reason
      return "missing_conversation" if conversation.blank?
      return "missing_recipient" if recipient_id.to_s.blank?
      return "blank_reply" if reply_text.to_s.strip.blank?

      nil
    end

    def comment_blocking_reason
      return "missing_comment_context" if comment.blank?
      return "missing_owned_media_context" if resolved_media_id.blank?
      return "missing_parent_comment_id" if resolved_parent_comment_id.blank?
      return "business_echo_comment" if business_echo_comment?
      return "duplicate_comment_reply" if duplicate_comment_reply?
      return "blank_reply" if reply_text.to_s.strip.blank?

      nil
    end

    def resolved_media_id
      media_id.to_s.presence || comment&.media_id.to_s.presence
    end

    def resolved_parent_comment_id
      parent_comment_id.to_s.presence || comment&.comment_id.to_s.presence
    end

    def business_echo_comment?
      commenter_id = comment&.commenter_id.to_s
      commenter_id.present? && commenter_id == instagram_account&.ig_user_id.to_s
    end

    def duplicate_comment_reply?
      return false if resolved_parent_comment_id.blank?

      comment_sent? || assistant_reply_recorded?
    end

    def comment_sent?
      comment&.status&.slug.to_s == "comment_reply_sent"
    end

    def assistant_reply_recorded?
      InstagramComment.where(role: "assistant").find_each.any? do |assistant_comment|
        assistant_comment.parent_comment_id.to_s == resolved_parent_comment_id
      end
    end
  end
end
