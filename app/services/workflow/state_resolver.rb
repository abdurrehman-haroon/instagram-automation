module Workflow
  class StateResolver
    PRODUCT_REFERENCE_TYPES = %w[external_link instagram_reference text_reference image_only none].freeze
    ROUTING_STATUSES = InstagramConversation::ROUTING_STATUSES.freeze
    GENERIC_TEXT_REFERENCES = [
      "this", "that", "same", "same one", "this one", "that one",
      "item", "product", "article", "yeh", "ye", "woh", "wo", "is type ka",
      "یہ", "وہ", "یہی", "وہی", "اسی"
    ].freeze

    def initialize(current_state:, classification:, latest_message:, batch:)
      @current_state = InstagramConversation.normalize_conversation_state(current_state)
      @classification = classification.deep_stringify_keys
      @latest_message = latest_message
      @batch = batch
    end

    def plan
      {
        "reply_objective" => reply_objective,
        "conversation_kind" => conversation_kind,
        "needs_business_context" => needs_business_context?,
        "intake_path" => intake_path
      }
    end

    def apply(extracted_facts:)
      facts = normalize_facts(extracted_facts)
      state = current_state.deep_dup

      state["conversation_kind"] = resolved_conversation_kind(facts: facts)
      state["product_reference_type"] = resolved_reference_type(facts: facts)
      state["product_reference_value"] = resolved_reference_value(facts: facts)
      state["uk_link_request_count"] = uk_link_request_count
      state["uk_link_request_count"] += 1 if reply_objective == "request_uk_link_for_custom_order"

      details = state["customer_details"].deep_dup
      %w[phone city size variation].each do |field|
        candidate = facts[field].presence
        details[field] = candidate if candidate.present?
      end
      state["customer_details"] = details

      faq_topic = facts["faq_topic"].to_s.strip.presence
      state["faq_topics_asked"] = (Array(state["faq_topics_asked"]) + [faq_topic]).uniq if faq_topic.present?

      state["human_review_recommended"] = human_review_recommended?(state: state)
      state["ready_for_human_followup"] = ready_for_human_followup?(state: state)
      state["routing_status"] = resolved_routing_status(state: state)

      InstagramConversation.normalize_conversation_state(state)
    end

    private

    attr_reader :batch, :classification, :current_state, :latest_message

    def reply_objective
      return "soft_close" if low_intent? && soft_close_only?
      return "answer_faq_and_intake" if mixed_faq_and_product?
      return weak_reference_objective if weak_or_missing_reference?
      return external_link_objective if link_present?
      return instagram_objective if instagram_context_present?
      return "answer_faq" if faq_only?

      "request_product_reference"
    end

    def needs_business_context?
      %w[
        answer_faq
        answer_faq_and_intake
        collect_product_context
        request_instagram_reference
        custom_order_quote_intake
        request_uk_link_for_custom_order
      ].include?(reply_objective)
    end

    def normalize_facts(value)
      source = value.is_a?(Hash) ? value.deep_stringify_keys : {}
      {
        "intent" => normalize_enum(source["intent"], allowed: %w[product_intake faq unclear], fallback: "unclear"),
        "faq_topic" => source["faq_topic"].to_s.strip.presence,
        "product_reference_type" => normalize_enum(source["product_reference_type"], allowed: PRODUCT_REFERENCE_TYPES, fallback: "none"),
        "product_reference_value" => source["product_reference_value"].to_s.strip.presence,
        "phone" => source["phone"].to_s.strip.presence,
        "city" => source["city"].to_s.strip.presence,
        "size" => source["size"].to_s.strip.presence,
        "variation" => source["variation"].to_s.strip.presence,
        "customer_ready_for_followup" => ActiveModel::Type::Boolean.new.cast(source["customer_ready_for_followup"])
      }
    end

    def resolved_conversation_kind(facts:)
      normalize_enum(facts["intent"], allowed: InstagramConversation::CONVERSATION_KINDS, fallback: conversation_kind)
    end

    def resolved_reference_type(facts:)
      candidate = candidate_reference_type(facts: facts)
      return candidate if candidate.present?

      current_state["product_reference_type"]
    end

    def resolved_reference_value(facts:)
      candidate_type = resolved_reference_type(facts: facts)
      candidate_value = reference_value_for(type: candidate_type, facts: facts)
      return candidate_value if candidate_value.present?

      current_state["product_reference_value"]
    end

    def human_review_recommended?(state:)
      usable_product_reference?(state: state)
    end

    def ready_for_human_followup?(state:)
      details = state.fetch("customer_details")
      usable_product_reference?(state: state) && details["phone"].present? && details["city"].present?
    end

    def resolved_routing_status(state:)
      return "ready_for_human_followup" if state["ready_for_human_followup"] == true
      return "human_review_recommended" if state["human_review_recommended"] == true
      return "needs_reference" if state["conversation_kind"] == "product_intake" && !usable_product_reference?(state: state)
      return "needs_customer_details" if state["conversation_kind"] == "product_intake" && !state["ready_for_human_followup"]
      return "faq_resolved" if state["conversation_kind"] == "faq"

      "awaiting_customer"
    end

    def missing_customer_details?
      details = current_state.fetch("customer_details")
      details["phone"].blank? || details["city"].blank?
    end

    def product_reference_available?
      usable_product_reference_for_planning?
    end

    def needs_reference?
      classification.dig("signals", "product_signal") && !usable_product_reference_for_planning?
    end

    def faq_only?
      conversation_kind == "faq" && !classification.dig("signals", "product_signal")
    end

    def low_intent?
      classification.dig("signals", "low_intent") == true
    end

    def faq_signal?
      classification.dig("signals", "faq_signal") == true
    end

    def soft_close_only?
      return false if faq_signal?
      return false if question_like?

      # Still allow soft-close only when the message is truly a pause/thanks/browsing
      # and not a real request for help.
      true
    end

    def question_like?
      text = latest_message&.content.to_s.downcase
      return false if text.blank?
      return true if text.include?("?")

      # Keep this deterministic and lightweight: treat common interrogatives/FAQ prompts as questions.
      text.match?(
        /\b(what|which|how|when|where|delivery|deliver|shipping|ship|dc|charges|cities|city|provide|services|service|process|order|refund|return|exchange)\b/ ||
        /\b(kya|kaise|kaisay|kese|kesy|kahan|kidhar|kab|kyun|kis|kitna|kitni|kitne|shehar|shehr)\b/ ||
        /(کیا|کیسے|کہاں|کب|کیوں|کس|کتنا|کتنی|کتنے|شہر)/
      )
    end

    def buyer_intent?
      classification.dig("signals", "buyer_intent") == true
    end

    def buyer_intent_strength
      classification.dig("signals", "buyer_intent_strength").to_s
    end

    def should_collect_customer_details?
      usable_product_reference_for_planning? && missing_customer_details? && buyer_intent_strength == "strong"
    end

    def ready_for_followup_by_state?
      usable_product_reference?(state: current_state) && !missing_customer_details?
    end

    def intake_path
      return "custom_order" if classification.dig("signals", "custom_order_path") == true
      return "instagram_item" if classification.dig("signals", "instagram_item_path") == true
      return "unknown" unless classification.dig("signals", "product_signal")

      "product_intake"
    end

    def link_present?
      classification.dig("signals", "link_present") == true
    end

    def link_uk_suitable?
      sanitize_signal(classification.dig("signals", "link_uk_suitable")) == "true"
    end

    def instagram_context_present?
      classification.dig("signals", "instagram_context_present") == true
    end

    def mixed_faq_and_product?
      classification.dig("signals", "mixed_faq_and_product") == true
    end

    def reference_clarity
      value = sanitize_signal(classification.dig("signals", "reference_clarity"))
      %w[usable weak none].include?(value) ? value : "none"
    end

    def weak_or_missing_reference?
      return false if usable_product_reference?(state: current_state)

      reference_clarity != "usable" || product_reference_type == "image_only"
    end

    def weak_reference_objective
      return "request_instagram_reference" if instagram_context_present?
      return "request_custom_order_link" if product_or_custom_order_ask?

      "request_product_reference"
    end

    def external_link_objective
      return "request_uk_link_for_custom_order" if !link_uk_suitable? && uk_link_request_count.zero?
      return "answer_faq_and_intake" if mixed_faq_and_product?
      return buyer_intent_followup_objective if buyer_intent_strength == "strong" && usable_product_reference_for_planning?

      "custom_order_quote_intake"
    end

    def instagram_objective
      return "request_instagram_reference" if reference_clarity == "weak"
      return "answer_faq_and_intake" if mixed_faq_and_product?
      return buyer_intent_followup_objective if buyer_intent_strength == "strong" && usable_product_reference_for_planning?

      "collect_product_context"
    end

    def buyer_intent_followup_objective
      missing_customer_details? ? "collect_customer_details" : "confirm_human_followup"
    end

    def instagram_reference_unclear?
      %w[none image_only text_reference].include?(product_reference_type)
    end

    def usable_product_reference?(state:)
      reference_type = state["product_reference_type"].to_s
      reference_value = state["product_reference_value"].to_s.strip

      case reference_type
      when "external_link", "instagram_reference"
        reference_value.present?
      when "text_reference"
        usable_text_reference?(reference_value)
      else
        false
      end
    end

    def usable_text_reference?(value)
      text = value.to_s.squish.downcase
      return false if text.blank?
      return false if GENERIC_TEXT_REFERENCES.include?(text)

      text.length >= 8
    end

    def usable_product_reference_for_planning?
      return true if usable_product_reference?(state: current_state)

      reference_clarity == "usable" || (!link_uk_suitable? && uk_link_request_count.positive? && link_present?)
    end

    def conversation_kind
      normalize_enum(classification["primary_kind"], allowed: InstagramConversation::CONVERSATION_KINDS, fallback: "unclear")
    end

    def product_reference_type
      normalize_enum(classification["product_reference_type"], allowed: PRODUCT_REFERENCE_TYPES, fallback: "none")
    end

    def normalize_enum(value, allowed:, fallback:)
      item = value.to_s
      allowed.include?(item) ? item : fallback
    end

    def uk_link_request_count
      current_state["uk_link_request_count"].to_i
    end

    def sanitize_signal(value)
      value.to_s.gsub(/\e\[[\d;]*m/, "").strip.downcase
    end

    def product_or_custom_order_ask?
      classification.dig("signals", "product_signal") == true || link_present?
    end

    def candidate_reference_type(facts:)
      return "external_link" if batch.external_product_links.any?
      return "instagram_reference" if batch.shared_content.any?

      classified = product_reference_type
      candidate = if PRODUCT_REFERENCE_TYPES.include?(classified) && classified != "none"
        classified
      else
        facts["product_reference_type"]
      end

      current_usable = usable_product_reference?(state: current_state)
      return current_state["product_reference_type"] if current_usable && !candidate_usable?(type: candidate, facts: facts)

      candidate
    end

    def candidate_usable?(type:, facts:)
      case type.to_s
      when "external_link"
        batch.external_product_links.any? && (link_uk_suitable? || uk_link_request_count.positive?)
      when "instagram_reference"
        batch.shared_content.any? || facts["product_reference_value"].present?
      when "text_reference"
        usable_text_reference?(facts["product_reference_value"] || latest_message&.content.to_s)
      else
        false
      end
    end

    def reference_value_for(type:, facts:)
      return batch.external_product_links.first if type == "external_link" && batch.external_product_links.any?
      return instagram_reference_value if type == "instagram_reference" && batch.shared_content.any?

      facts["product_reference_value"]
    end

    def instagram_reference_value
      item = batch.shared_content.first || {}
      item["media_id"].presence ||
        item["asset_url"].presence ||
        item["title"].presence ||
        item["content_type"].presence
    end
  end
end
