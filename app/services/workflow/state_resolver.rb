module Workflow
  # Turns what the model understood into the chat's new flow state: what was asked or refused, the language and
  # the stage. Items live on the lead (Leads::TurnItems) and the customer's details on their contact.
  # The model never decides that something is a lead: Lead#stage_for does.
  class StateResolver
    ASKABLE = %w[product more_items phone city address confirm].freeze
    COUNTED_ASKS = %w[more_items phone city address confirm].freeze
    # Asking more often than this is nagging.
    MAX_ASKS = 2

    # Details the bot stops chasing: refused, or asked twice with no answer. The reply that asks the second time
    # still waits for that answer, so the team isn't handed a lead while the bot is asking for its city.
    def self.settled(state)
      [ *Lead::DETAILS.keys, "confirm" ].select do |detail|
        asked_out = state.dig("ask_counts", detail).to_i >= MAX_ASKS && state["last_asked"] != detail
        Array(state["refused"]).include?(detail) || asked_out
      end
    end

    def initialize(current_state:, details:, facts:, lead:, contact:)
      @current_state = current_state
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
      if COUNTED_ASKS.include?(asked)
        times_asked = state["ask_counts"][asked].to_i + 1
        state["ask_counts"] = state["ask_counts"].merge(asked => times_asked)
      end
      state["inappropriate_quiet"] = facts["inappropriate"] == true
      state["language"] = facts["language"].presence || state["language"]

      ready = false
      if lead
        stage_now = lead.stage_for(contact, phone_given: details["phone_number"].present?, settled: StateResolver.settled(state))
        ready = lead.stage == "ready" || stage_now == "ready"
      end
      state["stage"] = stage_for(state, ready: ready)
      state
    end

    private

    attr_reader :contact, :current_state, :details, :facts, :lead

    def items
      @items ||= lead ? lead.customer_items.to_a : []
    end

    def stage_for(state, ready:)
      return "ready_for_human" if ready
      # Turning down one item is not turning down everything: with another item wanted, the sale goes on.
      return "soft_closed" if state["refused"].include?("purchase") && items.none?(&:wants?)
      if items.empty?
        return facts["wants_to_buy"] == "yes" ? "needs_product_reference" : "new_or_unclear"
      end
      return "needs_buyer_intent" if items.none?(&:wants?)

      settled = StateResolver.settled(state)
      unconfirmed = settled.include?("confirm") || lead.nil? ? [] : lead.unconfirmed_details(contact)
      missing = (Lead.missing_details(contact, settled) + unconfirmed).first
      missing ? "needs_#{missing}" : "has_product_reference"
    end
  end
end
