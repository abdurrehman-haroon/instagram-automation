module LeadsHelper
  STAGE_TONES = { "browsing" => :muted, "interested" => :info, "contactable" => :warning, "ready" => :success }.freeze
  ITEM_STATUS_TONES = { "asked" => :muted, "wants" => :success, "declined" => :danger, "ordered" => :info }.freeze
  ORDER_TYPE_LABELS = { "custom" => "Custom order", "in_stock" => "In stock", "unknown" => "Unknown" }.freeze

  def lead_stage_badge(stage)
    tag.span(stage.to_s.humanize, class: badge_class(STAGE_TONES.fetch(stage.to_s, :default)))
  end

  def lead_state_badge(lead)
    lead.open? ? tag.span("Open", class: badge_class(:info)) : tag.span("Closed", class: badge_class(:muted))
  end

  def item_status_badge(status)
    tag.span(status.to_s.humanize, class: badge_class(ITEM_STATUS_TONES.fetch(status.to_s, :default)))
  end

  def order_type_label(order_type)
    ORDER_TYPE_LABELS.fetch(order_type.to_s, order_type.to_s.humanize)
  end
end
