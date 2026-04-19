require "uri"

module Workflow
  class LinkQualityEvaluator
    UK_HOST_ALLOWLIST = %w[
      boots.com
      jdsports.co.uk
      forbiddenplanet.com
      clubhousegolf.co.uk
      global.kurtgeiger.com
    ].freeze

    def self.signal_for(urls)
      return "unknown" if Array(urls).blank?

      values = Array(urls).filter_map { |url| classify(url.to_s) }
      return "unknown" if values.blank?

      values.include?("uk_suitable") ? true : false
    end

    def self.classify(url)
      uri = URI.parse(url)
      host = uri.host.to_s.downcase
      return "non_uk_or_unknown" if host.blank?
      return "uk_suitable" if uk_host?(host)

      "non_uk_or_unknown"
    rescue URI::InvalidURIError
      "non_uk_or_unknown"
    end

    def self.uk_host?(host)
      host.end_with?(".co.uk") || UK_HOST_ALLOWLIST.any? { |allowed| host == allowed || host.end_with?(".#{allowed}") }
    end

    private_class_method :uk_host?
  end
end
