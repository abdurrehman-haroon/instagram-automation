module Instagram
  module Policies
    class ReplyPolicyEnforcer
      DEFAULT_HANDOFF_LANGUAGE_PATTERN = /
        \b(
          hand(?:\s|-)?(?:you\s+)?over|
          human\s+(?:assistant|team)|
          team\s+will|
          finalize\s+your\s+order|
          finalise\s+your\s+order|
          continue\s+with\s+you\s+shortly
        )\b
      /ix

      def initialize(llm_result:, checkpoint_state:, eligibility:, flow_definition:, conversation_policy:)
        @llm_result = llm_result
        @checkpoint_state = checkpoint_state
        @eligibility = eligibility
        @flow_definition = flow_definition
        @conversation_policy = conversation_policy
      end

      def call
        metadata["authoritative_next_goal"] = authoritative_next_goal
        metadata["reply_override"] = false

        override = override_payload
        return llm_result unless override

        llm_result["reply_text"] = override.fetch("reply_text")
        llm_result["next_goal"] = authoritative_next_goal
        llm_result["contact_request"] = override.fetch("contact_request")
        llm_result["handoff_ready"] = false
        metadata["reply_override"] = true
        metadata["reply_override_reason"] = override.fetch("reason")
        llm_result
      end

      def quick_replies
        buyer_details = checkpoint_state.fetch("buyer_details")
        assistant_state = checkpoint_state.fetch("assistant_state")
        contact_request = llm_result.fetch("contact_request", {})
        return nil unless assistant_state["next_goal"] == "collect_city"
        return nil unless buyer_details["city_status"] == "missing"
        return nil unless ActiveModel::Type::Boolean.new.cast(contact_request["request_city"])
        return nil unless ActiveModel::Type::Boolean.new.cast(contact_request["city_quick_replies"])
        return nil unless city_quick_replies_enabled?
        return nil unless city_quick_replies_allowed_by_policy?

        Instagram::Delivery::QuickReplyBuilder.new.city_collection
      end

      private

      attr_reader :checkpoint_state, :conversation_policy, :eligibility, :flow_definition, :llm_result

      def metadata
        llm_result["llm_metadata"] ||= {}
      end

      def authoritative_next_goal
        checkpoint_state.dig("assistant_state", "next_goal").presence || "capture_product_context"
      end

      def override_payload
        case authoritative_next_goal
        when "collect_phone"
          return phone_collection_override if should_force_phone_collection?
        when "collect_city"
          return city_collection_override if should_force_city_collection?
        end

        if conversation_policy.mode == "strict_gate" && !eligibility["eligible"]
          return canonical_override_for(reason: "handoff_not_eligible")
        end

        if !eligibility["eligible"] && mentions_handoff_language?
          return canonical_override_for(reason: "handoff_not_eligible")
        end

        nil
      end

      def should_force_phone_collection?
        !requests_phone? || requests_city? || mentions_handoff_language?
      end

      def should_force_city_collection?
        return true if requests_phone?
        return true if mentions_handoff_language?
        return true unless requests_city?
        return false unless city_quick_replies_enabled?
        return false unless city_quick_replies_allowed_by_policy?

        !city_quick_replies_requested?
      end

      def canonical_override_for(reason:)
        case authoritative_next_goal
        when "collect_phone"
          phone_collection_override(reason: reason)
        when "collect_city"
          city_collection_override(reason: reason)
        else
          {
            "reply_text" => goal_reply_overrides.fetch(authoritative_next_goal, goal_reply_overrides.fetch("handoff")),
            "contact_request" => blank_contact_request,
            "reason" => reason
          }
        end
      end

      def phone_collection_override(reason: "phone_still_missing")
        {
          "reply_text" => collection_replies.fetch("phone", ConversationPolicy::DEFAULT_POLICY.dig("collection_replies", "phone")),
          "contact_request" => {
            "request_phone" => true,
            "request_city" => false,
            "city_quick_replies" => false
          },
          "reason" => reason
        }
      end

      def city_collection_override(reason: "city_still_missing")
        {
          "reply_text" => collection_replies.fetch("city", ConversationPolicy::DEFAULT_POLICY.dig("collection_replies", "city")),
          "contact_request" => {
            "request_phone" => false,
            "request_city" => true,
            "city_quick_replies" => city_quick_replies_enabled? && city_quick_replies_allowed_by_policy?
          },
          "reason" => reason
        }
      end

      def blank_contact_request
        {
          "request_phone" => false,
          "request_city" => false,
          "city_quick_replies" => false
        }
      end

      def requests_phone?
        contact_request = llm_result.fetch("contact_request", {})
        ActiveModel::Type::Boolean.new.cast(contact_request["request_phone"]) ||
          llm_result["reply_text"].to_s.match?(/\b(phone|number|mobile|contact number)\b/i)
      end

      def requests_city?
        contact_request = llm_result.fetch("contact_request", {})
        ActiveModel::Type::Boolean.new.cast(contact_request["request_city"]) ||
          ActiveModel::Type::Boolean.new.cast(contact_request["city_quick_replies"]) ||
          llm_result["reply_text"].to_s.match?(/\bcity\b/i)
      end

      def city_quick_replies_requested?
        contact_request = llm_result.fetch("contact_request", {})
        ActiveModel::Type::Boolean.new.cast(contact_request["city_quick_replies"])
      end

      def goal_reply_overrides
        conversation_policy.data.fetch("goal_reply_overrides", {})
      end

      def collection_replies
        conversation_policy.data.fetch("collection_replies", {})
      end

      def city_quick_replies_allowed_by_policy?
        ActiveModel::Type::Boolean.new.cast(
          conversation_policy.data.dig("quick_reply_rules", "collect_city", "enabled")
        )
      end

      def city_quick_replies_enabled?
        Array(flow_definition["checkpoints"]).any? do |checkpoint|
          checkpoint["slug"] == "collect_city" && checkpoint["quick_reply_enabled"] == true
        end
      end

      def mentions_handoff_language?
        llm_result["reply_text"].to_s.match?(handoff_language_pattern)
      end

      def handoff_language_pattern
        terms = conversation_policy.data.fetch("handoff_language_terms", [])
        return DEFAULT_HANDOFF_LANGUAGE_PATTERN if terms.blank?

        joined = terms.map { |term| Regexp.escape(term.to_s) }.join("|")
        /\b(?:#{joined})\b/i
      end
    end
  end
end
