class AddConversationStateToInstagramConversations < ActiveRecord::Migration[8.0]
  class InstagramConversation < ApplicationRecord
    self.table_name = "instagram_conversations"
  end

  def up
    add_column :instagram_conversations, :conversation_state, :jsonb, null: false, default: {}

    InstagramConversation.reset_column_information
    default_state = {
      "conversation_kind" => "unclear",
      "product_reference_type" => "none",
      "product_reference_value" => nil,
      "customer_details" => {
        "phone" => nil,
        "city" => nil,
        "size" => nil,
        "variation" => nil
      },
      "faq_topics_asked" => [],
      "routing_status" => "awaiting_customer",
      "human_review_recommended" => false,
      "ready_for_human_followup" => false
    }

    say_with_time "Backfilling instagram_conversations.conversation_state" do
      InstagramConversation.find_each do |conversation|
        legacy = conversation[:sales_checkpoint_state].is_a?(Hash) ? conversation[:sales_checkpoint_state].deep_stringify_keys : {}
        buyer_details = legacy.fetch("buyer_details", {})

        product_reference_type = case legacy["product_reference_type"].to_s
        when "external_link"
          "external_link"
        when "instagram_share"
          "instagram_reference"
        else
          "none"
        end

        phone = buyer_details["phone_number_value"].presence
        city = buyer_details["city_value"].presence
        has_reference = product_reference_type != "none"
        ready = has_reference && phone.present? && city.present?

        state = default_state.deep_dup
        state["product_reference_type"] = product_reference_type
        state["product_reference_value"] = legacy["product_reference_value"].presence
        state["customer_details"]["phone"] = phone
        state["customer_details"]["city"] = city
        state["conversation_kind"] = has_reference ? "product_intake" : "unclear"
        state["human_review_recommended"] = has_reference
        state["ready_for_human_followup"] = ready
        state["routing_status"] = if ready
          "ready_for_human_followup"
        elsif has_reference
          "needs_customer_details"
        else
          "awaiting_customer"
        end

        conversation.update_columns(conversation_state: state)
      end
    end
  end

  def down
    remove_column :instagram_conversations, :conversation_state
  end
end

