module Workflow
  module Checkpoints
    class Tracker
    COMMERCIAL_SIGNAL_KEYWORDS = {
      "pricing_discussed" => %w[price pricing quote quoted cost total amount budget payment pay deposit],
      "delivery_discussed" => %w[delivery shipping ship shipped dispatch dispatched timeline eta arrive arrival courier],
      "charges_discussed" => %w[charge charges fee fees duty duties customs import shipping-fee shippingcost],
      "purchase_intent_confirmed" => %w[buy buying order ordered proceed payment checkout reserve confirm confirmed ready final finalize]
    }.freeze

    def initialize(conversation:, inbound_batch:, llm_result:, buyer_details:, flow_definition: nil)
      @conversation = conversation
      @inbound_batch = inbound_batch
      @llm_result = llm_result
      @buyer_details = (buyer_details || {}).deep_stringify_keys
      @flow_definition = flow_definition.deep_stringify_keys
    end

    def call
      state = conversation.sales_checkpoint_state.deep_dup
      previous_state = state.deep_dup

      state["product_reference_type"] = resolved_product_reference_type
      state["product_reference_value"] = resolved_product_reference_value

      commercial = state.fetch("commercial_checkpoints")
      commercial["product_context_captured"] = product_context_captured?
      assistant_updates.each do |key, value|
        next unless COMMERCIAL_SIGNAL_KEYWORDS.key?(key)

        commercial[key] = true if ActiveModel::Type::Boolean.new.cast(value)
      end
      COMMERCIAL_SIGNAL_KEYWORDS.each_key do |key|
        commercial[key] = true if commercial_signal_detected?(key)
      end

      state["buyer_details"] = state.fetch("buyer_details").merge(buyer_details)
      state["assistant_state"] = state.fetch("assistant_state").merge(
        "next_goal" => resolved_next_goal(state),
        "last_checkpoint_source" => previous_state == state ? state.dig("assistant_state", "last_checkpoint_source") : "rails"
      )

      normalized_state = InstagramConversation.normalize_sales_checkpoint_state(state)
      conversation.update!(sales_checkpoint_state: normalized_state)
      normalized_state
    end

    private

    attr_reader :buyer_details, :conversation, :flow_definition, :inbound_batch, :llm_result

    def assistant_updates
      llm_result.fetch("checkpoint_updates", {}).slice(
        "pricing_discussed",
        "delivery_discussed",
        "charges_discussed",
        "purchase_intent_confirmed"
      )
    end

    def product_context_captured?
      resolved_product_reference_type != "unknown"
    end

    def resolved_product_reference_type
      return "instagram_share" if combined_shared_content.any?
      return "external_link" if combined_external_links.any?

      "unknown"
    end

    def resolved_product_reference_value
      combined_shared_content.first&.dig("media_id").presence || combined_external_links.first
    end

    def combined_shared_content
      @combined_shared_content ||= begin
        items = Array(inbound_batch.shared_content)
        if items.blank?
          items = recent_customer_messages.flat_map { |message| Array(message.payload["shared_content"]) }
        end
        items.filter_map { |item| item.is_a?(Hash) ? item.stringify_keys : nil }.uniq
      end
    end

    def combined_external_links
      @combined_external_links ||= begin
        items = Array(inbound_batch.external_product_links)
        if items.blank?
          items = recent_customer_messages.flat_map { |message| Array(message.payload["external_product_links"]) }
        end
        items.map(&:to_s).reject(&:blank?).uniq
      end
    end

    def recent_customer_messages
      @recent_customer_messages ||= conversation.instagram_messages
        .where(direction: :inbound, role: :customer)
        .recent_first
        .limit(12)
        .to_a
    end

    def recent_messages_text
      @recent_messages_text ||= begin
        recent_messages = conversation.instagram_messages.recent_first.limit(12)
        (recent_messages.map(&:summary) + recent_messages.filter_map(&:content)).join(" ").downcase
      end
    end

    def commercial_signal_detected?(key)
      Array(COMMERCIAL_SIGNAL_KEYWORDS[key]).any? do |term|
        recent_messages_text.include?(term.tr("-", " ")) || recent_messages_text.include?(term)
      end
    end

    def resolved_next_goal(state)
      Workflow::Checkpoints::Planner.new(
        checkpoint_state: state,
        flow_definition: flow_definition
      ).call
    end

    end
  end
end
