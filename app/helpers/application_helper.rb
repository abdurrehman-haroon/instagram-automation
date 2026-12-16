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

  def sidebar_partial
    admin_page? ? "admin/sidebar" : "consumer/sidebar"
  end

  def active_nav_class(paths)
    current = Array(paths).any? { |path| request.path.start_with?(path) }
    current ? "nav-link active" : "nav-link"
  end

  BADGE_TONES = %i[success warning danger info muted].freeze

  def badge_class(tone = :default)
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
    variant == :primary ? "button primary" : "button"
  end
end
