require "uri"

module Workflow
  module Contacts
    class ExternalProductLinkExtractor
      SUPPORTED_SCHEMES = %w[http https].freeze
      TRAILING_PUNCTUATION = /[\]\)>,.!?;:]+\z/

      def call(text:)
        URI.extract(text.to_s, SUPPORTED_SCHEMES)
          .map { |url| url.to_s.sub(TRAILING_PUNCTUATION, "") }
          .reject(&:blank?)
          .uniq
      rescue URI::InvalidURIError
        []
      end
    end
  end
end
