class ConversationStatePresenter
  def initialize(value)
    @state = value.is_a?(Hash) ? value.deep_stringify_keys : {}
  end

  def intent
    fetch("intent") || fetch("conversation_kind")
  end

  def product_reference
    value = fetch("product_reference")
    return value if value.present?

    type = fetch("product_reference_type")
    ref = fetch("product_reference_value")
    [type, ref].compact.join(": ").presence
  end

  def missing_fields
    explicit = Array(fetch("missing_fields") || fetch_in("customer_details", "missing")).map(&:to_s).reject(&:blank?)
    return explicit if explicit.any?

    details = collected_fields
    %w[phone city].select { |key| details[key].blank? }
  end

  def collected_fields
    value = fetch("collected_fields") || fetch("customer_details")
    value.is_a?(Hash) ? value : {}
  end

  def eligibility_summary
    return fetch("eligibility_summary") if fetch("eligibility_summary").present?

    routing = fetch("routing_status")
    ready = @state["ready_for_human_followup"] == true
    review = @state["human_review_recommended"] == true
    return "ready_for_human_followup" if ready
    return "human_review_recommended" if review

    routing
  end

  def stage
    fetch("stage")
  end

  def handoff_reason
    fetch("handoff_reason") || fetch("human_review_reason")
  end

  def next_action
    fetch("next_action") || fetch("stage") || fetch("routing_status")
  end

  def raw_json
    @state
  end

  private

  def fetch(key)
    value = @state[key]
    value.presence
  end

  def fetch_in(*keys)
    keys.reduce(@state) { |memo, key| memo.is_a?(Hash) ? memo[key] : nil }
  end
end
