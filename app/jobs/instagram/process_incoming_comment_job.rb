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
      reply = find_or_build_comment!(comment_id: comment_id, incoming_webhook: incoming_webhook, role: "customer")
      reply.payload = comment_payload(incoming_webhook: incoming_webhook, comment_id: comment_id)
      reply.save! if reply.new_record? || reply.changed?

      if self_authored
        if reply.role.to_s == "assistant"
          # This is our own assistant comment we already recorded at send time.
          reply.update!(incoming_webhook: incoming_webhook) if reply.incoming_webhook_id.blank?
          return
        end
      end

      # Skip replies-to-comments (we only want to engage on top-level comments for now).
      if comment["parent_id"].to_s.strip.present?
        role = self_authored ? "human" : "customer"
        record_skipped!(comment: reply, incoming_webhook: incoming_webhook, reason: "comment_reply_thread", role: role)
        return
      end

      # Meta sends comment events for our own comments too. We never auto-reply to self-authored comments.
      if self_authored
        record_skipped!(comment: reply, incoming_webhook: incoming_webhook, reason: "self_authored_comment", role: "human")
        return
      end

      if reply.media_id.blank?
        record_skipped!(comment: reply, incoming_webhook: incoming_webhook, reason: "missing_owned_media_context", role: "customer")
        return
      end

      if duplicate_reply?(reply)
        record_skipped!(comment: reply, incoming_webhook: incoming_webhook, reason: "duplicate_comment_reply", role: "customer")
        return
      end

      if Messaging::HumanEscalationDetector.matches?(comment["text"])
        record_skipped!(comment: reply, incoming_webhook: incoming_webhook, reason: "commenter_requested_human", role: "customer")
        deliver_comment_handoff_email!(account: account, comment: reply)
        return
      end

      planner = Workflow::CommentReplyPlanner.new(comment_text: comment["text"].to_s)
      plan = planner.call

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

      policy = Messaging::OutboundPolicy.new(
        channel: "instagram_comment",
        comment: reply,
        instagram_account: account,
        media_id: reply.media_id,
        parent_comment_id: comment_id,
        reply_text: plan.fetch("reply_text")
      )
      if policy.blocked?
        record_skipped!(comment: reply, incoming_webhook: incoming_webhook, reason: policy.blocking_reason, role: "customer")
        return
      end

      response = Messaging::Delivery::CommentReplier.new(account: account).call(
        comment_id: comment_id,
        reply_text: plan.fetch("reply_text"),
        comment: reply,
        media_id: reply.media_id,
        parent_comment_id: comment_id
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

    def find_or_build_comment!(comment_id:, incoming_webhook:, role:)
      InstagramComment.find_or_initialize_by(comment_id: comment_id).tap do |comment|
        comment.incoming_webhook = incoming_webhook if comment.incoming_webhook_id.blank?
        comment.role = role.to_s.presence || "customer" if comment.role.blank?
      end
    end

    def record_skipped!(comment:, incoming_webhook:, reason:, role:)
      comment.incoming_webhook = incoming_webhook if comment.incoming_webhook_id.blank?
      comment.status = InstagramComment.status_by_slug!("comment_reply_skipped") unless comment.status&.slug.to_s == "comment_reply_sent"
      comment.role = role.to_s.presence || "system"
      comment.save! if comment.new_record? || comment.changed?
      comment.payload = comment.payload.merge(
        "provider" => "meta_graph",
        "action" => "comment_reply",
        "comment_id" => comment.comment_id,
        "skipped" => true,
        "reason" => reason
      ).compact
      comment.touch
    end

    def comment_payload(incoming_webhook:, comment_id:)
      payload = incoming_webhook.payload || {}
      event = payload["event"] || {}
      {
        "entry" => payload["entry"],
        "event" => event,
        "comment" => event["comment"],
        "media" => event["media"],
        "comment_id" => comment_id
      }.compact
    end

    def duplicate_reply?(comment)
      return true if comment.status&.slug.to_s == "comment_reply_sent"

      InstagramComment.where(role: "assistant").find_each.any? do |assistant_comment|
        assistant_comment.parent_comment_id.to_s == comment.comment_id.to_s
      end
    end

    def deliver_comment_handoff_email!(account:, comment:)
      return if account.email.blank?
      return if comment.payload["handoff_email_sent"] == true

      HandoffMailer.with(
        comment: comment,
        summary: comment_handoff_summary(comment),
        recipient: account.email
      ).comment_handoff.deliver_now
      comment.payload = comment.payload.merge("handoff_email_sent" => true)
      comment.touch
    rescue StandardError => e
      Rails.logger.error("process_incoming_comment.handoff_email_failed comment_id=#{comment.comment_id} error=#{e.class}: #{e.message}")
    end

    def comment_handoff_summary(comment)
      {
        "reason" => "Commenter requested human support",
        "comment_text" => comment.comment_text,
        "comment_id" => comment.comment_id,
        "media_id" => comment.media_id,
        "incoming_webhook_id" => comment.incoming_webhook_id,
        "commenter_username" => comment.commenter_username,
        "commenter_id" => comment.commenter_id
      }.compact
    end
  end
end
