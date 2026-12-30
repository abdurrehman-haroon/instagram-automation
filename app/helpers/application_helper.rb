module ApplicationHelper
  def pretty_json(value)
    JSON.pretty_generate(value || {})
  rescue JSON::GeneratorError, TypeError
    value.to_s
  end

  # Admin pages and the business's own pages each have their own menu.
  def admin_page?
    controller_path.start_with?("admin/")
  end

  # A sidebar link, highlighted on its own section.
  def nav_link(label, path, exact: false)
    active = exact ? request.path == path : request.path.start_with?(path)
    classes = active ? "bg-brand-400 text-white" : "text-ink-200 hover:bg-white/5 hover:text-white"
    link_to label, path, class: "flex items-center rounded-lg px-3 py-2 text-sm font-medium transition-colors #{classes}", aria: { current: (active ? "page" : nil) }
  end

  def sidebar_partial
    admin_page? ? "admin/sidebar" : "consumer/sidebar"
  end

  BADGE_TONES = %i[success warning danger info muted].freeze
  UI_BUTTONS = %i[primary secondary ghost danger].freeze

  def badge_class(tone = :default)
    "ui-badge ui-badge-#{BADGE_TONES.include?(tone) ? tone : :default}"
  end

  # Who has a chat: the bot, the team, or nobody because it is personal. Test chats say so.
  def chat_owner_badge(conversation)
    contact = conversation.instagram_contact
    tone, text = if contact.personal? then [ :info, "Personal" ]
    elsif contact.maybe_personal? then [ :warning, "Personal?" ]
    elsif contact.test? then [ :info, "Test" ]
    elsif conversation.handoff_active? then [ :warning, "With you" ]
    else [ :muted, "Bot" ]
    end
    tag.span(text, class: badge_class(tone))
  end

  # "5 minutes ago", or a dash when there is no time.
  def time_ago(time)
    time ? "#{time_ago_in_words(time)} ago" : "–"
  end

  # One line of a message for lists, saying who sent it when it wasn't the customer.
  def message_preview(message)
    sender = { "assistant" => "Bot: ", "human" => "Team: " }[message.role]
    "#{sender}#{message.summary}"
  end

  def public_contact(email)
    email ? mail_to(email) : "the business through Instagram DM"
  end

  def permission_usage_location(permission)
    {
      "instagram_basic" => "Meta OAuth account connection",
      "instagram_manage_messages" => "Instagram DM webhooks and DM replies",
      "instagram_manage_comments" => "Instagram comment webhooks and owned-media comment replies"
    }.fetch(permission.to_s, "Meta integration")
  end

  # Only the primary button has its own style. The other variants in the views (:secondary, :ghost, :danger)
  # say what the button is for and look the same.
  def button_class(variant = :default)
    "ui-btn ui-btn-#{UI_BUTTONS.include?(variant) ? variant : :secondary}"
  end
end
