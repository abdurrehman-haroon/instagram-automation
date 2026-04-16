module Workflow
  module Handoff
    class SummaryBuilder
    def initialize(conversation:, account:, inbound_batch:, llm_result:, eligibility:)
      @conversation = conversation
      @account = account
      @inbound_batch = inbound_batch
      @llm_result = llm_result
      @eligibility = eligibility
    end

    def call
      checkpoint_state = conversation.sales_checkpoint_state
      buyer_details = checkpoint_state.fetch("buyer_details")

      {
        "customer" => {
          "contact_id" => conversation.instagram_contact_id,
          "display_name" => conversation.instagram_contact&.display_name,
          "ig_scoped_user_id" => conversation.instagram_contact&.ig_scoped_user_id,
          "username" => conversation.instagram_contact&.username,
          "phone_number" => conversation.instagram_contact&.phone_number,
          "city" => conversation.instagram_contact&.city,
          "city_status" => buyer_details["city_status"]
        }.compact,
        "conversation" => {
          "id" => conversation.id,
          "platform_conversation_id" => conversation.platform_conversation_id,
          "status_slug" => conversation.status&.slug,
          "disposition_slug" => conversation.disposition&.slug
        }.compact,
        "reachback" => {
          "channel" => "instagram_dm",
          "recipient_id" => conversation.instagram_contact&.ig_scoped_user_id,
          "account_email" => account.email
        }.compact,
        "product_reference" => {
          "type" => checkpoint_state["product_reference_type"],
          "value" => checkpoint_state["product_reference_value"]
        },
        "shared_content" => Array(eligibility["shared_content"]),
        "external_product_links" => Array(eligibility["external_product_links"]),
        "assistant" => {
          "intent" => llm_result["intent"],
          "handoff_ready" => llm_result["handoff_ready"],
          "next_goal" => llm_result["next_goal"],
          "contact_request" => llm_result["contact_request"] || {},
          "checkpoint_updates" => llm_result["checkpoint_updates"] || {}
        },
        "flow" => {
          "slug" => eligibility.dig("flow_definition", "slug"),
          "name" => eligibility.dig("flow_definition", "name"),
          "required_checkpoint_slugs" => Array(eligibility["required_checkpoint_slugs"])
        },
        "eligibility_checks" => eligibility["checks"] || {},
        "checkpoint_state" => checkpoint_state,
        "buyer_details" => buyer_details,
        "recent_customer_turn" => {
          "message_ids" => inbound_batch.message_ids,
          "batch_cutoff" => inbound_batch.batch_cutoff,
          "assistant_input" => inbound_batch.assistant_input
        },
        "recent_messages" => recent_message_summaries,
        "side_effects" => existing_side_effects
      }
    end

    private

    attr_reader :account, :conversation, :eligibility, :inbound_batch, :llm_result

    def recent_message_summaries
      conversation.instagram_messages.recent_first.limit(8).map do |message|
        {
          "id" => message.id,
          "role" => message.role,
          "direction" => message.direction,
          "summary" => message.summary,
          "timestamp" => message.timestamp
        }.compact
      end.reverse
    end

    def existing_side_effects
      conversation.handoff_summary.fetch("side_effects", {})
    end
    end
  end
end
