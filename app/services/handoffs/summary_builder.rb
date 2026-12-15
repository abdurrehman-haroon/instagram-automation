module Handoffs
  class SummaryBuilder
    RECENT_MESSAGES_LIMIT = 5

    # Prices read from the customer's product links, as the websites show them (UK prices include VAT).
    def self.website_prices(conversation_state)
      Array(conversation_state["custom_order_prices"]).map do |price|
        "#{price["name"] || "Item"}: #{price["currency"] == "GBP" ? "£" : "#{price["currency"]} "}#{price["amount"]} (#{price["link"] || "from a screenshot"})"
      end
    end

    def initialize(conversation: nil, batch: nil, conversation_state: nil, inbound_message: nil, comment: nil, reason: nil)
      @conversation = conversation
      @batch = batch
      @conversation_state = (conversation_state || conversation&.conversation_state || {}).deep_stringify_keys
      @inbound_message = inbound_message
      @comment = comment
      @reason = reason
    end

    def call
      comment ? comment_summary : conversation_summary
    end

    private

    attr_reader :batch, :comment, :conversation, :conversation_state, :inbound_message, :reason

    def conversation_summary
      {
        "customer" => customer_payload,
        "conversation" => { "id" => conversation.id },
        "product" => product_of_interest,
        "product_reference" => product_reference_payload,
        "photo_description" => conversation_state["image_description"].presence,
        "website_prices" => website_prices,
        "handoff_reason" => conversation_handoff_reason,
        "latest_customer_message" => latest_customer_message,
        "collected_info" => collected_info,
        "missing_info" => missing_info,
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
          "timestamp" => message.timestamp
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

    def product_of_interest
      value = conversation_state["product_reference_value"].to_s.strip
      value.presence || "Not identified"
    end

    def product_reference_payload
      metadata = conversation_state.fetch("product_reference_metadata", {}).deep_stringify_keys
      metadata = latest_batch_reference_metadata if metadata.blank?
      {
        "type" => conversation_state["product_reference_type"].to_s.presence,
        "value" => product_of_interest,
        "source" => metadata["source"].presence,
        "route" => metadata["route"].presence,
        "route_label" => reference_route_label(metadata["route"]),
        "content_type" => metadata["content_type"].presence,
        "media_id" => metadata["media_id"].presence,
        "asset_url" => metadata["asset_url"].presence,
        "title" => metadata["title"].presence,
        "primary_text" => reference_primary_text(metadata),
        "secondary_text" => reference_secondary_text(metadata),
        "action_label" => reference_action_label(metadata),
        "preview_url" => reference_preview_url(metadata),
        "source_attachment_types" => Array(metadata["source_attachment_types"]).map(&:to_s).reject(&:blank?).uniq
      }.compact
    end

    def latest_batch_reference_metadata
      item = Array(batch&.shared_content).first
      return {} unless item.is_a?(Hash)

      item = item.deep_stringify_keys
      attachment_types = Array(item["source_attachment_types"]).map(&:to_s)
      {
        "source" => "instagram",
        "route" => reference_route_for(item: item, attachment_types: attachment_types),
        "content_type" => item["content_type"].presence,
        "media_id" => item["media_id"].presence,
        "asset_url" => item["asset_url"].presence,
        "title" => item["title"].presence,
        "source_attachment_types" => attachment_types
      }.compact
    end

    def reference_route_for(item:, attachment_types:)
      return "story_reply" if item["content_type"].to_s == "story" || attachment_types.include?("story")
      return "message_reply" if item["content_type"].to_s == "reply" || attachment_types.include?("reply_to")
      return "post_share" if item["content_type"].to_s == "post"

      "instagram_reference"
    end

    def reference_route_label(route)
      case route.to_s
      when "custom_order"
        "Custom Order Link"
      when "story_reply"
        "Instagram Story Reply"
      when "message_reply"
        "Instagram Reply Context"
      when "post_share"
        "Instagram Post"
      when "post_comment"
        "Comment On Instagram Post"
      else
        route.to_s.humanize.presence || "Product Reference"
      end
    end

    def reference_primary_text(metadata)
      metadata["title"].presence ||
        metadata["media_id"].presence ||
        product_of_interest
    end

    def reference_secondary_text(metadata)
      parts = []
      parts << metadata["content_type"].to_s.humanize if metadata["content_type"].present?
      parts << "Media ID #{metadata['media_id']}" if metadata["media_id"].present?
      parts.join(" - ").presence
    end

    def reference_action_label(metadata)
      case metadata["route"].to_s
      when "custom_order"
        "Open product link"
      when "story_reply"
        "Open story asset"
      when "post_share"
        "Open post asset"
      else
        "Open reference"
      end
    end

    def reference_preview_url(metadata)
      return nil unless metadata["source"].to_s == "instagram"
      return nil unless metadata["asset_url"].present?
      return metadata["asset_url"] if %w[story post reply].include?(metadata["content_type"].to_s)

      nil
    end

    def conversation_handoff_reason
      return "Customer asked to speak with a human." if reason.to_s == "user_requested_human"
      return "Existing customer asking about their order (where it is, when it arrives, or a payment)." if reason.to_s == Dms::OrderStatusReply::REASON
      return "Interested buyer with required contact details collected for human follow-up." if ready_for_followup?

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

    def website_prices
      self.class.website_prices(conversation_state)
    end

    def collected_info
      details = conversation_state.fetch("customer_details", {})
      contact = conversation.instagram_contact
      {
        "phone" => details["phone"].to_s.strip.presence || contact&.phone_number,
        "city" => details["city"].to_s.strip.presence || contact&.city
      }.compact
    end

    def missing_info
      details = collected_info
      %w[phone city].select { |field| details[field].to_s.strip.blank? }
    end

    def ready_for_followup?
      conversation_state["ready_for_human_followup"] == true
    end
  end
end
