require "uri"

module Workflow
  class LinkQualityEvaluator
    UK_HOST_ALLOWLIST = %w[
      boots.com
      jdsports.co.uk
      forbiddenplanet.com
      clubhousegolf.co.uk
      global.kurtgeiger.com
      johnlewis.com
      selfridges.com
      harrods.com
      marksandspencer.com
    ].freeze

    # Any .co.uk site, or one of the UK shops on .com addresses we know.
    def self.uk_shop?(url)
      host = URI.parse(url.to_s).host.to_s.downcase
      return false if host.blank?

      host.end_with?(".co.uk") || UK_HOST_ALLOWLIST.any? { |allowed| host == allowed || host.end_with?(".#{allowed}") }
    rescue URI::InvalidURIError
      false
    end
  end
end
