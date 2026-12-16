module Workflow
  # Turns what the model understood, plus what code read for itself, into the conversation's new state.
  # The model never decides that something is a lead: that happens here.
  class StateResolver
    def initialize(current_state:, batch:, details:, facts:)
      @current_state = InstagramConversation.normalize_conversation_state(current_state)
      @batch = batch
      @details = details
      @facts = facts
    end

    def call
      state = current_state.deep_dup
      apply_product_reference(state)

      customer = state["customer_details"]
      customer["phone"] = details["phone_number"].presence || customer["phone"]
      customer["city"] = details["city_value"].presence || facts["city"].presence || customer["city"]
      customer["size"] = facts["size"].presence || customer["size"]

      refused = Array(state["refused"])
      refused |= [ facts["refused"] ] if facts["refused"].present? && facts["refused"] != "none"
      refused -= [ "phone" ] if details["phone_number"].present?
      refused -= [ "city" ] if details["city_value"].present? || facts["city"].present?
      refused -= [ "purchase" ] if facts["wants_to_buy"] == "yes"
      state["refused"] = refused

      asked = facts["asked"].to_s
      state["last_asked"] = asked.presence_in(%w[product phone city])
      state["ask_counts"] = state["ask_counts"].merge(asked => state["ask_counts"][asked].to_i + 1) if %w[phone city].include?(asked)
      state["inappropriate_quiet"] = facts["inappropriate"] == true

      state["buyer_intent_strength"] = buyer_intent(refused: refused)
      state["language"] = facts["language"].presence || state["language"]
      state["image_description"] = facts["image_description"].presence || state["image_description"]

      product = state["product_reference_value"].present?
      strong = state["buyer_intent_strength"] == "strong"
      state["conversation_kind"] = "product_intake" if product
      state["human_review_recommended"] = product
      state["ready_for_human_followup"] = product && strong && customer["phone"].present? && customer["city"].present?
      state["stage"] = stage_for(state)
      state["routing_status"] = routing_status_for(state)

      InstagramConversation.normalize_conversation_state(state)
    end

    # How valuable this conversation is to the team right now, or nil.
    def lead_level(state)
      return "ready" if state["ready_for_human_followup"]

      product = state["product_reference_value"].present?
      strong = state["buyer_intent_strength"] == "strong"
      # A number saved from an earlier chat is not news until they show interest again.
      phone_is_news = details["phone_number"].present? || product || strong
      return "contactable" if state.dig("customer_details", "phone").present? && phone_is_news

      "interested" if product && strong
    end

    private

    attr_reader :batch, :current_state, :details, :facts

    # A link or a shared post is certain, and so is an item read from a screenshot: the newest one becomes the
    # product. The model's own description only fills the gap when there is none of these.
    def apply_product_reference(state)
      link = batch.external_product_links.to_a.first
      shared = batch.shared_content.to_a.first

      if link
        state["product_reference_type"] = "external_link"
        state["product_reference_value"] = link
        state["product_reference_metadata"] = { "source" => "external_link", "route" => "custom_order", "asset_url" => link }
      elsif shared
        shared = shared.deep_stringify_keys
        state["product_reference_type"] = "instagram_reference"
        state["product_reference_value"] = shared["media_id"].presence || shared["asset_url"].presence ||
          shared_title(shared).presence || shared["content_type"].presence
        state["product_reference_metadata"] = {
          "source" => "instagram",
          "route" => shared_route(shared),
          "content_type" => shared["content_type"].presence,
          "media_id" => shared["media_id"].presence,
          "asset_url" => shared["asset_url"].presence,
          "title" => shared_title(shared).presence,
          "source_attachment_types" => Array(shared["source_attachment_types"]).map(&:to_s).compact_blank.uniq
        }.compact
      elsif facts["photo_item"].present?
        state["product_reference_type"] = "text_reference"
        state["product_reference_value"] = facts["photo_item"]
        state["product_reference_metadata"] = { "source" => "screenshot" }
      elsif facts["product_reference"].present? && !%w[external_link instagram_reference].include?(state["product_reference_type"]) &&
          state.dig("product_reference_metadata", "source") != "screenshot"
        state["product_reference_type"] = "text_reference"
        state["product_reference_value"] = facts["product_reference"]
      end
    end

    def shared_route(item)
      types = Array(item["source_attachment_types"]).map(&:to_s)
      return "story_reply" if item["content_type"] == "story" || types.include?("story")
      return "message_reply" if item["content_type"] == "reply" || types.include?("reply_to")
      return "post_share" if item["content_type"] == "post"

      "instagram_reference"
    end

    def shared_title(item)
      title = item["title"].to_s.strip.presence
      return title if title && title != "Instagram reply context"

      types = Array(item["source_attachment_types"]).map(&:to_s)
      return "Instagram story reply reference" if item["content_type"] == "story" || types.include?("story")
      return "Instagram reply reference" if item["content_type"] == "reply" || types.include?("reply_to")

      title
    end

    def buyer_intent(refused:)
      return "none" if refused.include?("purchase") || facts["wants_to_buy"] == "no"
      # Sending a number is as clear as saying yes.
      return "strong" if details["phone_number"].present? || facts["wants_to_buy"] == "yes"

      current_state["buyer_intent_strength"]
    end

    def stage_for(state)
      return "ready_for_human" if state["ready_for_human_followup"]
      return "soft_closed" if state["refused"].include?("purchase")

      strong = state["buyer_intent_strength"] == "strong"
      if state["product_reference_value"].blank?
        return strong ? "needs_product_reference" : "new_or_unclear"
      end
      return "needs_buyer_intent" unless strong
      return "needs_phone" if state.dig("customer_details", "phone").blank?
      return "needs_city" if state.dig("customer_details", "city").blank?

      "has_product_reference"
    end

    def routing_status_for(state)
      case state["stage"]
      when "soft_closed" then "soft_closed"
      when "ready_for_human" then "ready_for_human_followup"
      when "needs_product_reference" then "needs_reference"
      when "needs_phone", "needs_city" then "needs_customer_details"
      else state["human_review_recommended"] ? "human_review_recommended" : "awaiting_customer"
      end
    end
  end
end
