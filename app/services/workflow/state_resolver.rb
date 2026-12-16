module Workflow
  # Turns what the model understood into the chat's new flow state: what was asked or refused, the language and
  # the stage. Items live on the lead (Leads::TurnItems) and the customer's details on their contact.
  # The model never decides that something is a lead: Lead#stage_for does.
  class StateResolver
    ASKABLE = %w[product more_items phone city address].freeze
    COUNTED_ASKS = %w[more_items phone city address].freeze

    def initialize(current_state:, details:, facts:, lead:, contact:)
      @current_state = InstagramConversation.normalize_conversation_state(current_state)
      @details = details
      @facts = facts
      @lead = lead
      @contact = contact
    end

    def call
      state = current_state.deep_dup

      refused = Array(state["refused"])
      refused |= [ facts["refused"] ] if facts["refused"].present? && facts["refused"] != "none"
      refused -= [ "phone" ] if details["phone_number"].present?
      refused -= [ "city" ] if details["city_value"].present? || facts["city"].present?
      refused -= [ "address" ] if facts["address"].present?
      refused -= [ "purchase" ] if facts["wants_to_buy"] == "yes"
      state["refused"] = refused

      asked = facts["asked"].to_s
      state["last_asked"] = asked.presence_in(ASKABLE)
      state["ask_counts"] = state["ask_counts"].merge(asked => state["ask_counts"][asked].to_i + 1) if COUNTED_ASKS.include?(asked)
      state["inappropriate_quiet"] = facts["inappropriate"] == true
      state["language"] = facts["language"].presence || state["language"]

      state["conversation_kind"] = "product_intake" if items.any?
      state["human_review_recommended"] = items.any?
      state["ready_for_human_followup"] = lead&.stage == "ready"
      state["stage"] = stage_for(state)
      state["routing_status"] = routing_status_for(state)

      InstagramConversation.normalize_conversation_state(state)
    end

    private

    attr_reader :contact, :current_state, :details, :facts, :lead

    def items
      @items ||= lead ? lead.customer_items.to_a : []
    end

    def stage_for(state)
      return "ready_for_human" if state["ready_for_human_followup"]
      return "soft_closed" if state["refused"].include?("purchase")
      return (facts["wants_to_buy"] == "yes" ? "needs_product_reference" : "new_or_unclear") if items.empty?
      return "needs_buyer_intent" if items.none?(&:wants?)
      return "needs_phone" if contact.phone_number.blank?
      return "needs_city" if contact.city.blank?
      return "needs_address" if contact.address.blank?

      "has_product_reference"
    end

    def routing_status_for(state)
      case state["stage"]
      when "soft_closed" then "soft_closed"
      when "ready_for_human" then "ready_for_human_followup"
      when "needs_product_reference" then "needs_reference"
      when "needs_phone", "needs_city", "needs_address" then "needs_customer_details"
      else state["human_review_recommended"] ? "human_review_recommended" : "awaiting_customer"
      end
    end
  end
end
