module Instagram
  class ProcessIncomingCommentJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0

    def perform(incoming_webhook_id)
      incoming_webhook = IncomingWebhook.find_by(id: incoming_webhook_id)
      return unless incoming_webhook
      return unless incoming_webhook.event_type == "comment"

      event = incoming_webhook.payload["event"] || {}
      comment = event["comment"] || {}
      comment_id = incoming_webhook.message_id.to_s.presence || comment["id"].to_s.presence
      return if comment_id.blank?

      account = InstagramAccount.singleton
      return unless account.connected?

      from_id = comment.dig("from", "id").to_s
      self_authored = from_id.present? && from_id == account.ig_user_id.to_s

      if self_authored
        existing = InstagramComment.find_by(comment_id: comment_id)
        if existing&.role.to_s == "assistant"
          # This is our own assistant comment we already recorded at send time.
          existing.update!(incoming_webhook: incoming_webhook) if existing.incoming_webhook_id.blank?
          return
        end
      end

      # Skip replies-to-comments (we only want to engage on top-level comments for now).
      if comment["parent_id"].to_s.strip.present?
        role = self_authored ? "human" : "customer"
        record_skipped!(comment_id: comment_id, incoming_webhook: incoming_webhook, reason: "comment_reply_thread", role: role)
        return
      end

      # Meta sends comment events for our own comments too. We never auto-reply to self-authored comments.
      if self_authored
        record_skipped!(comment_id: comment_id, incoming_webhook: incoming_webhook, reason: "self_authored_comment", role: "human")
        return
      end

      planner = Workflow::CommentReplyPlanner.new(comment_text: comment["text"].to_s)
      plan = planner.call

      reply = InstagramComment.find_or_initialize_by(comment_id: comment_id)
      reply.incoming_webhook = incoming_webhook if reply.incoming_webhook_id.blank?
      reply.role = "customer" if reply.role.blank?
      reply.reply_text = plan["reply_text"].to_s.presence

      if plan["should_reply"] != true
        reply.status = InstagramComment.status_by_slug!("comment_reply_skipped")
        reply.save! if reply.new_record? || reply.changed?
        reply.payload = {
          "provider" => "meta_graph",
          "action" => "comment_reply",
          "comment_id" => comment_id,
          "skipped" => true,
          "reason" => plan["reason"]
        }.compact
        reply.touch
        return
      end

      response = Messaging::Delivery::CommentReplier.new(account: account).call(
        comment_id: comment_id,
        reply_text: plan.fetch("reply_text")
      )

      reply.status = InstagramComment.status_by_slug!("comment_reply_sent")
      reply.save! if reply.new_record? || reply.changed?
      reply.payload = {
        "provider" => "meta_graph",
        "action" => "comment_reply",
        "comment_id" => comment_id,
        "request" => { "message" => plan.fetch("reply_text") },
        "response" => response
      }.compact
      reply.touch

      assistant_comment_id = response.is_a?(Hash) ? response["id"].to_s.presence : nil
      if assistant_comment_id.present?
        assistant_comment = InstagramComment.find_or_initialize_by(comment_id: assistant_comment_id)
        assistant_comment.role = "assistant"
        assistant_comment.reply_text = plan.fetch("reply_text")
        assistant_comment.status = InstagramComment.status_by_slug!("comment_reply_sent")
        assistant_comment.save! if assistant_comment.new_record? || assistant_comment.changed?
        assistant_comment.payload = {
          "provider" => "meta_graph",
          "action" => "comment_reply",
          "comment_id" => assistant_comment_id,
          "parent_comment_id" => comment_id,
          "request" => { "message" => plan.fetch("reply_text") },
          "response" => response
        }.compact
        assistant_comment.touch
      end
    rescue StandardError => e
      error_message = "#{e.class}: #{e.message}"
      Rails.logger.error("process_incoming_comment.failed webhook_id=#{incoming_webhook_id} comment_id=#{comment_id} error=#{error_message}")

      begin
        reply ||= InstagramComment.find_or_initialize_by(comment_id: comment_id.to_s)
        reply.incoming_webhook = IncomingWebhook.find_by(id: incoming_webhook_id) if reply.incoming_webhook_id.blank?
        reply.reply_text = reply.reply_text.to_s.presence
        reply.status = InstagramComment.status_by_slug!("comment_reply_failed")
        reply.disposition = reply.status.dispositions.active.find_by(slug: Messaging::FailureDisposition.slug_for(error_message: error_message))
        reply.role = "customer" if reply.role.blank?
        reply.save! if reply.new_record? || reply.changed?
        reply.payload = {
          "provider" => "meta_graph",
          "action" => "comment_reply",
          "comment_id" => comment_id.to_s.presence,
          "error" => error_message
        }.compact
        reply.touch
      rescue StandardError => record_error
        Rails.logger.error("process_incoming_comment.failed_recording_error webhook_id=#{incoming_webhook_id} error=#{record_error.class}: #{record_error.message}")
      end

      raise
    end

    def record_skipped!(comment_id:, incoming_webhook:, reason:, role:)
      reply = InstagramComment.find_or_initialize_by(comment_id: comment_id)
      reply.incoming_webhook = incoming_webhook if reply.incoming_webhook_id.blank?
      reply.status = InstagramComment.status_by_slug!("comment_reply_skipped")
      reply.role = role.to_s.presence || "system"
      reply.save! if reply.new_record? || reply.changed?
      reply.payload = {
        "provider" => "meta_graph",
        "action" => "comment_reply",
        "comment_id" => comment_id,
        "skipped" => true,
        "reason" => reason
      }.compact
      reply.touch
    end
  end
end
