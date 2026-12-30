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

    # The UK part of a worldwide shop: "example.com/uk/en/…", "example.com/en-gb/…".
    UK_PATH = %r{\A/(?:uk|gb|en[-_](?:gb|uk)|(?:gb|uk)[-_]en)(?:/|\z)}i

    # Any .uk site, the UK side of a worldwide one ("uk.example.com"), or one of the UK shops on .com addresses we know.
    def self.uk_shop?(url)
      uri = URI.parse(url.to_s)
      host = uri.host.to_s.downcase
      return false if host.blank?

      host.end_with?(".uk") || host.delete_prefix("www.").start_with?("uk.") || uri.path.to_s.match?(UK_PATH) || UK_HOST_ALLOWLIST.any? { |allowed| host == allowed || host.end_with?(".#{allowed}") }
    rescue URI::InvalidURIError
      false
    end
  end
end
