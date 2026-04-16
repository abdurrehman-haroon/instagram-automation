module Workflow
  module Checkpoints
    class Planner
    def initialize(checkpoint_state:, flow_definition:)
      @checkpoint_state = InstagramConversation.normalize_sales_checkpoint_state(checkpoint_state)
      @flow_definition = flow_definition.deep_stringify_keys
    end

    def call
      checkpoints.each do |checkpoint|
        slug = checkpoint["slug"]
        next if checkpoint_complete?(slug)

        return slug
      end

      "handoff"
    end

    private

    attr_reader :checkpoint_state, :flow_definition

    def checkpoints
      Array(flow_definition["checkpoints"])
    end

    def checkpoint_complete?(slug)
      commercial = checkpoint_state.fetch("commercial_checkpoints")
      buyer_details = checkpoint_state.fetch("buyer_details")

      case slug.to_s
      when "capture_product_context"
        commercial["product_context_captured"] == true
      when "discuss_pricing"
        commercial["pricing_discussed"] == true
      when "discuss_delivery"
        commercial["delivery_discussed"] == true
      when "discuss_charges"
        commercial["charges_discussed"] == true
      when "confirm_purchase_intent"
        commercial["purchase_intent_confirmed"] == true
      when "collect_phone"
        buyer_details["phone_number_collected"] == true
      when "collect_city"
        %w[collected other].include?(buyer_details["city_status"])
      when "handoff"
        false
      else
        true
      end
    end
    end
  end
end
