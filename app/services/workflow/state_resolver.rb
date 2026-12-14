module Workflow
  class StateResolver
    PRODUCT_REFERENCE_TYPES = %w[external_link instagram_reference text_reference image_only none].freeze
    ROUTING_STATUSES = InstagramConversation::ROUTING_STATUSES.freeze
    GENERIC_TEXT_REFERENCES = [
      "this", "that", "same", "same one", "this one", "that one",
      "item", "product", "article", "yeh", "ye", "woh", "wo", "is type ka",
      "یہ", "وہ", "یہی", "وہی", "اسی"
    ].freeze
    NEGATIVE_BUYER_INTENT_PATTERNS = [
      /\b(no|nope|nah|nahi|nai|nahin|na)\b/,
      /\b(dont|don't|do not|not now|not interested|cancel|stop|leave|later)\b/,
      /\b(nahi chahiye|nai chahiye|nahi chaiya|nai chaiya|mat karo|mat kr)\b/,
      /(نہیں|نھي|نہ)/
    ].freeze

    def initialize(current_state:, classification:, latest_message:, batch:)
      @current_state = InstagramConversation.normalize_conversation_state(current_state)
      @classification = classification.deep_stringify_keys
      @latest_message = latest_message
      @batch = batch
    end

    def plan
      objective = reply_objective
      required_detail = next_required_detail_for_objective(objective)
      {
        "reply_objective" => objective,
        "conversation_kind" => conversation_kind,
        "needs_business_context" => needs_business_context?(objective: objective),
        "intake_path" => intake_path,
        "stage" => planned_stage_for(objective: objective),
        "next_required_detail" => required_detail,
        "allowed_question_topic" => allowed_question_topic_for(objective: objective, required_detail: required_detail),
        "max_questions" => max_questions_for(objective: objective),
        "plan_reason" => plan_reason_for(objective: objective)
      }
    end

    def apply(extracted_facts:)
      facts = normalize_facts(extracted_facts)
      state = current_state.deep_dup

      state["conversation_kind"] = resolved_conversation_kind(facts: facts)
      state["product_reference_type"] = resolved_reference_type(facts: facts)
      state["product_reference_value"] = resolved_reference_value(facts: facts)
      state["product_reference_metadata"] = resolved_reference_metadata(type: state["product_reference_type"], value: state["product_reference_value"])
      state["image_description"] = facts["image_description"] || state["image_description"]
      state["uk_link_request_count"] = uk_link_request_count
      state["uk_link_request_count"] += 1 if reply_objective == "request_uk_link_for_custom_order"
      state["buyer_intent_strength"] = resolved_buyer_intent_strength(facts: facts)
      state["intake_path"] = intake_path
      state["language"] = detected_language
      state["last_objective"] = reply_objective
      state["last_asked_detail"] = asked_detail_for(objective: reply_objective)
      state["last_plan_reason"] = plan_reason_for(objective: reply_objective)

      details = state["customer_details"].deep_dup
      %w[phone city size variation].each do |field|
        candidate = facts[field].presence
        details[field] = candidate if candidate.present?
      end
      state["customer_details"] = details

      faq_topic = facts["faq_topic"].to_s.strip.presence
      state["faq_topics_asked"] = (Array(state["faq_topics_asked"]) + [ faq_topic ]).uniq if faq_topic.present?
      if state["last_asked_detail"].present?
        state["asked_details"] = (Array(state["asked_details"]) + [ state["last_asked_detail"] ]).uniq
      end

      state["human_review_recommended"] = human_review_recommended?(state: state)
      state["ready_for_human_followup"] = ready_for_human_followup?(state: state, facts: facts)
      state["stage"] = resolved_stage(state: state, facts: facts)
      state["routing_status"] = resolved_routing_status(state: state)

      InstagramConversation.normalize_conversation_state(state)
    end

    private

    attr_reader :batch, :classification, :current_state, :latest_message

    def reply_objective
      @reply_objective ||= resolve_reply_objective
    end

    def resolve_reply_objective
      return "soft_close" if explicit_negative_buyer_intent?
      return "answer_faq_and_intake" if buyer_intent_checkpoint_faq?
      return "answer_faq_and_intake" if customer_detail_checkpoint_faq?
      return buyer_intent_followup_objective if advance_from_buyer_intent_checkpoint?
      return "soft_close" if low_intent? && soft_close_only?
      return "confirm_human_followup" if ready_for_followup_by_state?
      return buyer_intent_followup_objective if usable_product_reference_for_planning? && effective_buyer_intent_strength == "strong"
      return "answer_faq" if faq_only?
      return "answer_faq_and_intake" if mixed_faq_and_product? && usable_product_reference_for_planning?
      return "answer_faq_then_request_reference" if mixed_faq_and_product?
      return external_link_objective if link_present?
      return instagram_objective if instagram_context_present?
      return "acknowledge_reference_wait_for_intent" if usable_product_reference_for_planning? && product_signal?
      return weak_reference_objective if product_signal? && weak_or_missing_reference?

      "request_product_reference"
    end

    def needs_business_context?(objective: reply_objective)
      %w[
        answer_faq
        answer_faq_and_intake
        answer_faq_then_request_reference
        collect_product_context
        acknowledge_reference_wait_for_intent
        request_instagram_reference
        custom_order_quote_intake
        request_uk_link_for_custom_order
      ].include?(objective)
    end

    def normalize_facts(value)
      source = value.is_a?(Hash) ? value.deep_stringify_keys : {}
      faq_topic = source["faq_topic"].to_s.strip.presence
      faq_topic = nil if %w[none nil null no n/a na].include?(faq_topic.to_s.downcase)
      {
        "intent" => normalize_enum(source["intent"], allowed: %w[product_intake faq unclear], fallback: "unclear"),
        "faq_topic" => faq_topic,
        "product_reference_type" => normalize_enum(source["product_reference_type"], allowed: PRODUCT_REFERENCE_TYPES, fallback: "none"),
        "product_reference_value" => source["product_reference_value"].to_s.strip.presence,
        "phone" => source["phone"].to_s.strip.presence,
        "city" => source["city"].to_s.strip.presence,
        "size" => source["size"].to_s.strip.presence,
        "variation" => source["variation"].to_s.strip.presence,
        "image_description" => source["image_description"].to_s.strip.presence,
        "customer_ready_for_followup" => ActiveModel::Type::Boolean.new.cast(source["customer_ready_for_followup"])
      }
    end

    def resolved_conversation_kind(facts:)
      return "product_intake" if product_flow?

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

    def ready_for_human_followup?(state:, facts:)
      details = state.fetch("customer_details")
      usable_product_reference?(state: state) &&
        details["phone"].present? &&
        details["city"].present? &&
        ready_for_followup_signal?(facts: facts)
    end

    def resolved_routing_status(state:)
      return "soft_closed" if state["stage"] == "soft_closed"
      return "ready_for_human_followup" if state["ready_for_human_followup"] == true
      return "needs_reference" if state["last_asked_detail"] == "product_reference" && !usable_product_reference?(state: state)
      return "needs_reference" if state["conversation_kind"] == "product_intake" && !usable_product_reference?(state: state)
      return "needs_customer_details" if should_collect_customer_details_for_state?(state: state)
      return "human_review_recommended" if state["human_review_recommended"] == true
      return "faq_resolved" if state["conversation_kind"] == "faq"

      "awaiting_customer"
    end

    def missing_customer_details?
      details = projected_customer_details
      details["phone"].blank? || details["city"].blank?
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

    def product_signal?
      classification.dig("signals", "product_signal") == true || product_flow?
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
      usable_product_reference_for_planning? && missing_customer_details? && effective_buyer_intent_strength == "strong"
    end

    def ready_for_followup_by_state?
      usable_product_reference_for_planning? && !missing_customer_details? && effective_buyer_intent_strength == "strong"
    end

    def intake_path
      return "custom_order" if classification.dig("signals", "custom_order_path") == true
      return "instagram_item" if classification.dig("signals", "instagram_item_path") == true
      return "custom_order" if current_reference_type == "external_link"
      return "custom_order" if external_url?(current_reference_value)
      return "instagram_item" if current_reference_type == "instagram_reference"
      return current_state["intake_path"] if current_state["intake_path"].to_s != "unknown"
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

      "request_product_reference"
    end

    def external_link_objective
      return "request_uk_link_for_custom_order" if !link_uk_suitable? && uk_link_request_count.zero?
      return "answer_faq_and_intake" if mixed_faq_and_product?
      return buyer_intent_followup_objective if effective_buyer_intent_strength == "strong" && usable_product_reference_for_planning?

      "custom_order_quote_intake"
    end

    def instagram_objective
      return "request_instagram_reference" if reference_clarity == "weak"
      return "answer_faq_and_intake" if mixed_faq_and_product?
      return buyer_intent_followup_objective if effective_buyer_intent_strength == "strong" && usable_product_reference_for_planning?

      "acknowledge_reference_wait_for_intent"
    end

    def buyer_intent_followup_objective
      case next_required_detail_for(state: current_state)
      when "phone"
        "collect_phone"
      when "city"
        "collect_city"
      else
        "confirm_human_followup"
      end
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
      return true if current_reference_type == "external_link" && current_reference_value.present?

      reference_clarity == "usable" || (!link_uk_suitable? && uk_link_request_count.positive? && link_present?)
    end

    def conversation_kind
      return "product_intake" if product_flow?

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

    def candidate_reference_type(facts:)
      return "external_link" if batch.external_product_links.any?
      return "instagram_reference" if batch.shared_content.any?
      return "external_link" if current_reference_type == "text_reference" && external_url?(current_reference_value)
      return current_reference_type if durable_current_reference?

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
        (batch.external_product_links.any? || current_reference_type == "external_link") &&
          (link_uk_suitable? || uk_link_request_count.positive? || current_reference_value.present?)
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
      return current_reference_value if %w[external_link instagram_reference].include?(type.to_s) && current_reference_value.present?

      facts["product_reference_value"]
    end

    def resolved_reference_metadata(type:, value:)
      metadata = reference_metadata_for(type: type, value: value)
      return metadata if metadata.present?

      current_state.fetch("product_reference_metadata", {})
    end

    def reference_metadata_for(type:, value:)
      case type.to_s
      when "external_link"
        return {} if value.blank?

        {
          "source" => "external_link",
          "route" => "custom_order",
          "asset_url" => value
        }
      when "instagram_reference"
        instagram_reference_metadata
      else
        {}
      end
    end

    def instagram_reference_metadata
      item = (batch.shared_content.first || {}).deep_stringify_keys
      return {} if item.blank?

      {
        "source" => "instagram",
        "route" => instagram_reference_route(item),
        "content_type" => item["content_type"].presence,
        "media_id" => item["media_id"].presence,
        "asset_url" => item["asset_url"].presence,
        "title" => instagram_reference_title(item).presence,
        "source_attachment_types" => Array(item["source_attachment_types"]).map(&:to_s).reject(&:blank?).uniq
      }.compact
    end

    def instagram_reference_route(item)
      attachment_types = Array(item["source_attachment_types"]).map(&:to_s)
      return "story_reply" if item["content_type"].to_s == "story" || attachment_types.include?("story")
      return "message_reply" if item["content_type"].to_s == "reply" || attachment_types.include?("reply_to")
      return "post_share" if item["content_type"].to_s == "post"

      "instagram_reference"
    end

    def instagram_reference_value
      item = batch.shared_content.first || {}
      item["media_id"].presence ||
        item["asset_url"].presence ||
        instagram_reference_title(item).presence ||
        item["content_type"].presence
    end

    def instagram_reference_title(item)
      title = item["title"].to_s.strip.presence
      return title if title.present? && title != "Instagram reply context"
      return "Instagram story reply reference" if item["content_type"].to_s == "story"
      return "Instagram story reply reference" if Array(item["source_attachment_types"]).map(&:to_s).include?("story")
      return "Instagram reply reference" if item["content_type"].to_s == "reply"
      return "Instagram reply reference" if Array(item["source_attachment_types"]).map(&:to_s).include?("reply_to")

      title
    end

    def next_required_detail_for(state:)
      details = state.fetch("customer_details", {}).deep_stringify_keys
      details["phone"] = projected_customer_details["phone"] if state.equal?(current_state)
      details["city"] = projected_customer_details["city"] if state.equal?(current_state)

      return "phone" if details["phone"].blank?
      return "city" if details["city"].blank?

      nil
    end

    def next_required_detail_for_objective(objective)
      case objective
      when "collect_phone"
        "phone"
      when "collect_city"
        "city"
      when "answer_faq_and_intake"
        next_required_detail_for(state: current_state) if customer_detail_collection_active?
      when "request_product_reference", "request_custom_order_link", "request_instagram_reference", "request_uk_link_for_custom_order", "answer_faq_then_request_reference"
        "product_reference"
      else
        nil
      end
    end

    def allowed_question_topic_for(objective:, required_detail:)
      return required_detail if required_detail.present?
      return "none" if %w[confirm_human_followup soft_close acknowledge_reference_wait_for_intent].include?(objective)

      nil
    end

    def max_questions_for(objective:)
      %w[confirm_human_followup soft_close acknowledge_reference_wait_for_intent].include?(objective) ? 0 : 1
    end

    def planned_stage_for(objective:)
      case objective
      when "soft_close"
        "soft_closed"
      when "collect_phone"
        "needs_phone"
      when "collect_city"
        "needs_city"
      when "answer_faq_and_intake"
        case next_required_detail_for_objective(objective)
        when "phone"
          "needs_phone"
        when "city"
          "needs_city"
        else
          "needs_buyer_intent"
        end
      when "confirm_human_followup"
        "ready_for_human"
      when "answer_faq"
        "faq_only"
      when "acknowledge_reference_wait_for_intent", "custom_order_quote_intake"
        "needs_buyer_intent"
      when "request_product_reference", "request_custom_order_link", "request_instagram_reference", "request_uk_link_for_custom_order", "answer_faq_then_request_reference"
        "needs_product_reference"
      else
        "new_or_unclear"
      end
    end

    def plan_reason_for(objective:)
      case objective
      when "collect_phone", "collect_city"
        "usable_reference_and_strong_buyer_intent_missing_#{next_required_detail_for_objective(objective)}"
      when "confirm_human_followup"
        "usable_reference_and_required_customer_details_collected"
      when "request_uk_link_for_custom_order"
        "external_link_not_uk_suitable_first_request"
      when "request_product_reference", "request_custom_order_link", "request_instagram_reference"
        "missing_or_weak_product_reference"
      when "answer_faq_then_request_reference"
        "mixed_faq_and_product_without_usable_reference"
      when "answer_faq_and_intake"
        if customer_detail_collection_active?
          "faq_answered_before_missing_#{next_required_detail_for(state: current_state)}"
        else
          "mixed_faq_and_product_with_usable_reference"
        end
      when "acknowledge_reference_wait_for_intent"
        "usable_reference_without_strong_buyer_intent"
      when "soft_close"
        "low_intent_non_question"
      else
        objective
      end
    end

    def asked_detail_for(objective:)
      next_required_detail_for_objective(objective)
    end

    def resolved_buyer_intent_strength(facts:)
      return "none" if explicit_negative_buyer_intent?
      return "strong" if facts["customer_ready_for_followup"] == true
      return "strong" if effective_buyer_intent_strength == "strong"
      return "weak" if effective_buyer_intent_strength == "weak"

      "none"
    end

    def ready_for_followup_signal?(facts:)
      return false if explicit_negative_buyer_intent?

      facts["customer_ready_for_followup"] == true ||
        effective_buyer_intent_strength == "strong"
    end

    def should_collect_customer_details_for_state?(state:)
      usable_product_reference?(state: state) &&
        state["ready_for_human_followup"] != true &&
        state["buyer_intent_strength"].to_s == "strong" &&
        next_required_detail_for(state: state).present?
    end

    def resolved_stage(state:, facts:)
      return "soft_closed" if reply_objective == "soft_close"
      return "ready_for_human" if state["ready_for_human_followup"] == true
      return "faq_only" if state["conversation_kind"] == "faq" && !product_signal?
      return "answered_faq" if state["conversation_kind"] == "faq"
      return "needs_product_reference" if state["last_asked_detail"] == "product_reference" && !usable_product_reference?(state: state)
      return "needs_product_reference" if state["conversation_kind"] == "product_intake" && !usable_product_reference?(state: state)

      if state["conversation_kind"] == "product_intake" && usable_product_reference?(state: state)
        return "needs_phone" if state["buyer_intent_strength"].to_s == "strong" && next_required_detail_for(state: state) == "phone"
        return "needs_city" if state["buyer_intent_strength"].to_s == "strong" && next_required_detail_for(state: state) == "city"
        return "needs_buyer_intent"
      end

      facts["intent"] == "faq" ? "answered_faq" : "new_or_unclear"
    end

    def projected_customer_details
      @projected_customer_details ||= begin
        details = current_state.fetch("customer_details", {}).deep_dup
        details["phone"] ||= deterministic_details["phone_number"]
        details["city"] ||= deterministic_details["city_value"]
        details
      end
    end

    def deterministic_details
      @deterministic_details ||= Workflow::Contacts::DetailExtractor.new(inbound_batch: batch).call
    rescue StandardError
      {}
    end

    def detected_language
      text = latest_message&.content.to_s.downcase
      return current_state["language"] if text.blank? && current_state["language"].present?
      return "urdu" if text.match?(/[\u0600-\u06FF]/)
      return "roman_urdu" if text.match?(/\b(kya|kaise|kaisay|kese|kesy|chahiye|chahye|hai|hain|kar|kr|bata|kitna|kitni|kitne|shehar|shehr|theek|acha|shukriya)\b/)
      return "english" if text.match?(/[a-z]/)

      "unknown"
    end

    def effective_buyer_intent_strength
      return "none" if explicit_negative_buyer_intent?
      return "strong" if advance_from_buyer_intent_checkpoint?
      return "strong" if buyer_intent_strength == "strong" || current_state["buyer_intent_strength"].to_s == "strong"
      return "weak" if buyer_intent_strength == "weak" || current_state["buyer_intent_strength"].to_s == "weak"

      "none"
    end

    def advance_from_buyer_intent_checkpoint?
      return false unless usable_product_reference_for_planning?
      return false unless awaiting_buyer_intent?
      return false if explicit_negative_buyer_intent?
      return false if buyer_intent_checkpoint_faq?

      normalized_latest_text.present?
    end

    def explicit_negative_buyer_intent?
      return false unless usable_product_reference_for_planning?
      return false unless awaiting_buyer_intent?

      NEGATIVE_BUYER_INTENT_PATTERNS.any? { |pattern| normalized_latest_text.match?(pattern) }
    end

    def buyer_intent_checkpoint_faq?
      usable_product_reference_for_planning? && awaiting_buyer_intent? && faq_signal?
    end

    def customer_detail_checkpoint_faq?
      customer_detail_collection_active? && faq_signal?
    end

    def customer_detail_collection_active?
      usable_product_reference_for_planning? &&
        effective_buyer_intent_strength == "strong" &&
        next_required_detail_for(state: current_state).present?
    end

    def awaiting_buyer_intent?
      current_state["stage"].to_s == "needs_buyer_intent" ||
        current_state["last_objective"].to_s == "acknowledge_reference_wait_for_intent" ||
        current_state["last_plan_reason"].to_s == "usable_reference_without_strong_buyer_intent"
    end

    def normalized_latest_text
      @normalized_latest_text ||= latest_message&.content.to_s.downcase.squish.gsub(/([a-z])\1{2,}/, '\1\1')
    end

    def product_flow?
      current_state["conversation_kind"].to_s == "product_intake" ||
        usable_product_reference?(state: current_state) ||
        (current_reference_type == "text_reference" && external_url?(current_reference_value))
    end

    def durable_current_reference?
      %w[external_link instagram_reference].include?(current_reference_type) && current_reference_value.present?
    end

    def current_reference_type
      current_state["product_reference_type"].to_s
    end

    def current_reference_value
      current_state["product_reference_value"].to_s.strip.presence
    end

    def external_url?(value)
      value.to_s.match?(/\Ahttps?:\/\//i)
    end
  end
end
