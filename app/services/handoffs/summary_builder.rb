module Handoffs
  class SummaryBuilder
    RECENT_MESSAGES_LIMIT = 5

    def initialize(conversation: nil, batch: nil, inbound_message: nil, comment: nil, reason: nil)
      @conversation = conversation
      @batch = batch
      @inbound_message = inbound_message
      @comment = comment
      @reason = reason
    end

    def call
      comment ? comment_summary : conversation_summary
    end

    private

    attr_reader :batch, :comment, :conversation, :inbound_message, :reason

    def conversation_summary
      {
        "customer" => customer_payload,
        "conversation" => { "id" => conversation.id },
        "items" => items,
        "chat_summary" => conversation.summary.presence,
        "handoff_reason" => conversation_handoff_reason,
        "latest_customer_message" => latest_customer_message,
        "collected_info" => collected_info,
        "added_by_team" => added_by_team,
        "missing_info" => missing_info,
        "refused_info" => refused_info,
        "recent_messages" => recent_messages
      }
    end

    def comment_summary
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

    def recent_messages
      conversation.instagram_messages.recent_first.limit(RECENT_MESSAGES_LIMIT).map do |message|
        {
          "role" => message.role,
          "direction" => message.direction,
          "summary" => message.summary,
          "timestamp" => message.best_timestamp
        }.compact
      end
    end

    def customer_payload
      {
        "display_name" => conversation.instagram_contact&.display_name,
        "username" => conversation.instagram_contact&.username,
        "ig_scoped_user_id" => conversation.instagram_contact&.ig_scoped_user_id
      }.compact
    end

    # Every item of the open lead, the wanted ones first.
    def items
      lead = conversation.open_lead || conversation.leads.newest_first.first
      return [] if lead.nil?

      lead.customer_items.sort_by { |item| [ item.wants? ? 0 : 1, item.number ] }.map do |item|
        {
          "number" => item.number, "name" => item.label, "status" => item.status, "source" => item.source,
          "order_type" => item.order_type, "price" => item.price_text, "vat" => (format("£%.2f", item.vat) if item.vat),
          "variant" => item.variant, "quantity" => item.quantity, "url" => item.url, "needs_link" => (true if item.needs_link?), "from_team" => item_details_from_team(item), "media_id" => item.media_id, "description" => item.description
        }.compact
      end
    end

    def conversation_handoff_reason
      return "Customer asked to speak with a human." if reason.to_s == "user_requested_human"
      return "Customer asked for pictures of an item: send them in the chat." if reason.to_s == Dms::TopicReply::HANDOFF_REASONS["pictures"]
      return "Customer is frustrated with the bot's replies: please reply to them yourself." if reason.to_s == Dms::TopicReply::HANDOFF_REASONS["frustrated"]
      return "Existing customer asking about their order (where it is, when it arrives, or a payment)." if reason.to_s == Dms::OrderStatusReply::REASON
      if reason.to_s == Instagram::UnconfirmedOrderJob::REASON
        return "Order details complete, but NOT confirmed by the customer: they didn't answer when the bot asked if the order is correct."
      end
      return "Interested buyer with required contact details collected for human follow-up." if conversation&.stage == "ready_for_human"

      "Customer inquiry needs human follow-up."
    end

    def latest_customer_message
      text = batch&.latest_message&.content.to_s.strip
      return text if text.present?

      text = inbound_message&.content.to_s.strip
      return text if text.present?

      batch&.latest_message&.summary.to_s.strip.presence ||
        inbound_message&.summary.to_s.strip.presence ||
        "No text provided"
    end

    def collected_info
      contact = conversation.instagram_contact
      {
        "phone" => contact&.phone_number.presence,
        "city" => contact&.city.presence,
        "address" => contact&.address.presence
      }.compact.except(*conversation&.refused)
    end

    # Which of the details the team typed in on the dashboard. The bot got the others from the chat.
    def added_by_team
      contact = conversation.instagram_contact
      collected_info.keys.select { |name| contact.detail_source(Lead::DETAILS[name]) == "team" }
    end

    def item_details_from_team(item)
      { "name" => :name, "size or colour" => :variant, "quantity" => :quantity, "price" => :price }
        .select { |_label, field| item.detail_source(field) == "team" }.keys.presence
    end

    def missing_info
      Lead::DETAILS.keys - collected_info.keys
    end

    # Details they declined to give, or a saved one they don't want used. Without a number the team replies in Instagram DMs.
    def refused_info
      Array(conversation&.refused) & missing_info
    end
  end
end
