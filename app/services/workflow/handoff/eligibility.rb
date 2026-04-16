module Workflow
  module Handoff
    class Eligibility
    def initialize(conversation:, account:, business_content:, inbound_batch:, llm_result:, checkpoint_state: nil, flow_definition: nil)
      @conversation = conversation
      @account = account
      @business_content = business_content
      @inbound_batch = inbound_batch
      @llm_result = llm_result
      @checkpoint_state = InstagramConversation.normalize_sales_checkpoint_state(checkpoint_state || conversation.sales_checkpoint_state)
      @flow_definition = flow_definition.deep_stringify_keys
    end

    def call
      checks = base_checks.merge(required_checkpoint_checks).merge(
        "assistant_handoff_ready" => llm_result["handoff_ready"] == true
      )

      {
        "eligible" => checks.values.all?,
        "checks" => checks,
        "required_checkpoint_slugs" => required_checkpoint_slugs,
        "shared_content" => Array(inbound_batch.shared_content),
        "external_product_links" => Array(inbound_batch.external_product_links),
        "checkpoint_state" => checkpoint_state,
        "flow_definition" => flow_definition
      }
    end

    private

    attr_reader :account, :business_content, :checkpoint_state, :conversation, :flow_definition, :inbound_batch, :llm_result

    def base_checks
      {
        "owner_email_present" => account.email.present?,
        "not_already_handed_off" => !conversation.handoff_active?
      }
    end

    def required_checkpoint_slugs
      Array(flow_definition["checkpoints"]).select { |checkpoint| checkpoint["required_for_handoff"] }.map { |checkpoint| checkpoint["slug"] }
    end

    def required_checkpoint_checks
      required_checkpoint_slugs.index_with do |slug|
        checkpoint_completed?(slug)
      end
    end

    def checkpoint_completed?(slug)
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
        true
      else
        false
      end
    end

    end
  end
end
