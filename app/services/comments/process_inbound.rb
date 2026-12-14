module Comments
  class ProcessInbound
    SENT_DM_REPLY = "Hi! We’ve just sent you a DM about this. If you can’t see it, please check your message requests.".freeze

    def self.call(incoming_webhook_id:)
      new(incoming_webhook_id: incoming_webhook_id).call
    end

    def initialize(incoming_webhook_id:)
      @incoming_webhook_id = incoming_webhook_id
    end

    def call
      incoming_webhook = IncomingWebhook.find_by(id: incoming_webhook_id)
      return unless incoming_webhook&.comment_event?

      @incoming_webhook = incoming_webhook
      @comment = incoming_webhook.comment_payload
      @comment_id = incoming_webhook.platform_event_id.to_s.presence
      return if comment_id.blank?

      @account = InstagramAccount.singleton
      return unless account.connected?

      process_comment!
    rescue StandardError => e
      record_failure!(e)
      raise
    end

    private

    attr_reader :account, :comment, :comment_id, :incoming_webhook, :incoming_webhook_id, :reply

    def process_comment!
      self_authored = self_authored?
      @reply = find_or_build_comment!(role: "customer")
      reply.apply_webhook_event!(incoming_webhook)

      return link_assistant_echo! if self_authored && reply.role.to_s == "assistant"
      return skip!("self_authored_comment", role: "human") if self_authored

      link_comment_contact!

      return skip!("comment_reply_thread") if reply.reply_thread?
      return skip!("missing_owned_media_context") unless reply.owned_media_context?
      return skip!("duplicate_comment_reply") if reply.duplicate_replied?

      if Messaging::HumanEscalationDetector.matches?(comment["text"])
        skip!("commenter_requested_human")
        deliver_comment_handoff_email!
        return
      end

      plan = ReplyPlanner.new(comment_text: comment["text"].to_s).call
      reply.reply_text = plan["reply_text"].to_s.presence

      return skip!(plan["reason"]) if plan["should_reply"] != true

      sent_dm = PrivateReply.new(account: account).call(comment: reply, topic: plan.fetch("topic"))
      send_reply!(sent_dm ? SENT_DM_REPLY : plan.fetch("reply_text"))
    end

    def self_authored?
      from_id = comment.dig("from", "id").to_s
      from_id.present? && from_id == account.ig_user_id.to_s
    end

    def find_or_build_comment!(role:)
      InstagramComment.find_or_initialize_by(comment_id: comment_id).tap do |comment_record|
        comment_record.incoming_webhook = incoming_webhook if comment_record.incoming_webhook_id.blank?
        comment_record.role = role.to_s.presence || "customer" if comment_record.role.blank?
      end
    end

    def link_comment_contact!
      result = InstagramContact.upsert_from_instagram_identity!(
        ig_scoped_user_id: reply.commenter_id,
        username: reply.commenter_username,
        seen_at: reply.event_timestamp || incoming_webhook.received_at,
        payload: {
          "comment_identity" => {
            "commenter_id" => reply.commenter_id,
            "commenter_username" => reply.commenter_username,
            "last_comment_id" => comment_id
          }.compact
        }
      )
      contact = result&.contact
      return unless contact

      reply.update!(instagram_contact: contact) if reply.instagram_contact_id != contact.id
      Instagram::SyncContactProfileJob.perform_later(contact.id) if result.sync_profile?
    end

    def link_assistant_echo!
      reply.update!(incoming_webhook: incoming_webhook) if reply.incoming_webhook_id.blank?
    end

    def skip!(reason, role: "customer")
      reply.mark_skipped!(reason: reason, role: role, incoming_webhook: incoming_webhook)
    end

    def send_reply!(reply_text)
      response = Sender.new(account: account).call(
        comment_id: comment_id,
        reply_text: reply_text,
        comment: reply,
        media_id: reply.media_id,
        parent_comment_id: comment_id
      )

      reply.mark_sent!(response: response, reply_text: reply_text)
      record_assistant_comment!(response: response, reply_text: reply_text)
    rescue Messaging::OutboundPolicy::BlockedError => e
      skip!(e.blocking_reason)
    end

    def record_assistant_comment!(response:, reply_text:)
      assistant_comment_id = response.is_a?(Hash) ? response["id"].to_s.presence : nil
      return if assistant_comment_id.blank?

      assistant_comment = InstagramComment.find_or_initialize_by(comment_id: assistant_comment_id)
      assistant_comment.record_assistant_reply!(response: response, reply_text: reply_text, parent_comment_id: comment_id)
    end

    def deliver_comment_handoff_email!
      Handoffs::Notifier.new(account: account).comment(
        comment: reply,
        summary: Handoffs::SummaryBuilder.new(comment: reply).call
      )
    end

    def record_failure!(error)
      error_message = "#{error.class}: #{error.message}"
      Rails.logger.error("process_incoming_comment.failed webhook_id=#{incoming_webhook_id} comment_id=#{comment_id} error=#{error_message}")

      begin
        comment_record = reply || InstagramComment.find_or_initialize_by(comment_id: comment_id.to_s)
        if comment_record.incoming_webhook_id.blank?
          comment_record.incoming_webhook = incoming_webhook || IncomingWebhook.find_by(id: incoming_webhook_id)
        end
        comment_record.mark_failed!(error: error)
      rescue StandardError => record_error
        Rails.logger.error("process_incoming_comment.failed_recording_error webhook_id=#{incoming_webhook_id} error=#{record_error.class}: #{record_error.message}")
      end
    end
  end
end
