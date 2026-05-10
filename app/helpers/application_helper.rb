module ApplicationHelper
  def pretty_json(value)
    JSON.pretty_generate(value || {})
  rescue JSON::GeneratorError, TypeError
    value.to_s
  end

  def json_preview(value, length: 120)
    text = value.is_a?(String) ? value : pretty_json(value)
    text = text.to_s.gsub(/\s+/, " ").strip
    text.length > length ? "#{text[0, length]}..." : text
  end

  def safe_json_parse(text)
    JSON.parse(text)
  rescue JSON::ParserError
    nil
  end

  def active_nav_class(paths)
    current = request.path
    match = Array(paths).any? { |path| current.start_with?(path) }
    base = "nav-link"
    match ? "#{base} active" : base
  end

  def badge_class(tone = :default)
    map = {
      success: "badge success",
      warning: "badge warning",
      danger: "badge danger",
      info: "badge info",
      muted: "badge muted",
      default: "badge"
    }
    map.fetch(tone, map[:default])
  end

  def permission_usage_location(permission)
    {
      "instagram_basic" => "Meta OAuth account connection",
      "instagram_manage_messages" => "Instagram DM webhooks and DM replies",
      "instagram_manage_comments" => "Instagram comment webhooks and owned-media comment replies",
      "pages_show_list" => "Facebook Page lookup during Meta OAuth",
      "pages_read_engagement" => "Facebook Page and Instagram account linkage lookup"
    }.fetch(permission.to_s, "Meta integration")
  end

  def button_class(variant = :default)
    map = {
      default: "button",
      primary: "button primary",
      subtle: "button",
      danger: "button"
    }
    map.fetch(variant, map[:default])
  end
end
