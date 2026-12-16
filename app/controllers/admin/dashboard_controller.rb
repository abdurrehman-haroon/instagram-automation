module Admin
  class DashboardController < BaseController
    def index
      @instagram_account = InstagramAccount.singleton

      conversations = InstagramConversation.with_customer
      today = Time.zone.today

      @metrics = {
        total_conversations: conversations.count,
        active_handoffs: conversations.where(handoff_active: true).count,
        total_comments: InstagramComment.count,
        inbound_customer_today: InstagramMessage.where(direction: "inbound", role: "customer").where("DATE(COALESCE(received_at, created_at)) = ?", today).count,
        assistant_replies_today: InstagramMessage.not_failed.where(direction: "outbound", role: "assistant").where("DATE(COALESCE(sent_at, created_at)) = ?", today).count,
        human_replies_today: InstagramMessage.where(direction: "outbound", role: "human").where("DATE(COALESCE(sent_at, created_at)) = ?", today).count,
        missing_phone: conversations.missing_phone.count,
        missing_city: conversations.missing_city.count,
        latest_webhook_at: IncomingWebhook.maximum(:received_at),
        sending: DmSetting.current.send_replies?
      }

      @recent_conversations = conversations.recent_first.limit(10)

      @needs_attention = conversations
        .left_joins(:instagram_contact)
        .where(
          "instagram_conversations.handoff_active = :handoff OR instagram_contacts.phone_number IS NULL OR instagram_contacts.phone_number = '' OR instagram_contacts.city IS NULL OR instagram_contacts.city = ''",
          handoff: true
        )
        .recent_first
        .limit(15)
    end
  end
end
