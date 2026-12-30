module LeadsHelper
  STAGE_TONES = { "browsing" => :muted, "interested" => :info, "contactable" => :warning, "ready" => :success }.freeze
  ITEM_STATUS_TONES = { "asked" => :muted, "wants" => :success, "declined" => :danger, "ordered" => :info }.freeze
  ORDER_TYPE_LABELS = { "custom" => "Custom order", "in_stock" => "In stock", "unknown" => "Unknown" }.freeze

  # Shared lists link to the admin pages or the business pages, whichever the viewer is on.
  def leads_list_path(**params)
    admin_page? ? admin_leads_path(**params) : leads_path(**params)
  end

  def lead_page_path(lead)
    admin_page? ? admin_lead_path(lead) : lead_path(lead)
  end

  def chat_page_path(conversation)
    admin_page? ? admin_instagram_conversation_path(conversation) : conversation_path(conversation)
  end

  def team_chats_path
    admin_page? ? admin_instagram_conversations_path(handoff_active: "true") : conversations_path(handoff: 1)
  end

  def mark_item_ordered_path(lead, item)
    admin_page? ? mark_ordered_admin_lead_customer_item_path(lead, item) : mark_ordered_lead_item_path(lead, item)
  end

  DETAIL_SOURCES = {
    "team" => [ :info, "Team", "Your team added this on the dashboard" ],
    "bot" => [ :muted, "Bot", "The bot got this from the chat" ]
  }.freeze

  # A small "Team" or "Bot" tag: who added this detail. Nothing when it isn't known.
  def detail_source_tag(record, field)
    tone, text, title = DETAIL_SOURCES[record.detail_source(field)]
    tag.span(text, class: "#{badge_class(tone)} ui-source", title: title) if text
  end

  # A detail with its tag, or nil when there is no detail. text is for one shown in other words.
  def sourced(record, field, text = record[field])
    safe_join([ text, detail_source_tag(record, field) ].compact, " ") if text.present?
  end

  # "03000000000 [Bot] · Lahore [Team]", or nil when there is nothing.
  def detail_line(*parts)
    safe_join(parts.compact_blank, " · ").presence
  end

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
