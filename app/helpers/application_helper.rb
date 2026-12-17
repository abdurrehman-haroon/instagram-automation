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

  # The business's pages, styled with Tailwind (layouts/consumer).
  def consumer_page?
    controller_path.start_with?("consumer/")
  end

  # A sidebar link for the business pages, highlighted on its own section.
  def consumer_nav_link(label, path, exact: false)
    active = exact ? request.path == path : request.path.start_with?(path)
    classes = active ? "bg-brand-400 text-white" : "text-ink-200 hover:bg-white/5 hover:text-white"
    link_to label, path, class: "flex items-center rounded-lg px-3 py-2 text-sm font-medium transition-colors #{classes}", aria: { current: (active ? "page" : nil) }
  end

  def sidebar_partial
    admin_page? ? "admin/sidebar" : "consumer/sidebar"
  end

  def active_nav_class(paths)
    current = Array(paths).any? { |path| request.path.start_with?(path) }
    current ? "nav-link active" : "nav-link"
  end

  BADGE_TONES = %i[success warning danger info muted].freeze
  UI_BUTTONS = %i[primary secondary ghost danger].freeze

  def badge_class(tone = :default)
    return "ui-badge ui-badge-#{BADGE_TONES.include?(tone) ? tone : :default}" if consumer_page?

    BADGE_TONES.include?(tone) ? "badge #{tone}" : "badge"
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
    return "ui-btn ui-btn-#{UI_BUTTONS.include?(variant) ? variant : :secondary}" if consumer_page?

    variant == :primary ? "button primary" : "button"
  end
end
