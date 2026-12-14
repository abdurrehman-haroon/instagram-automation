require "base64"
require "json"
require "openssl"

module Meta
  # Verifies the signed_request Meta posts to the data deletion callback.
  class SignedRequest
    # Returns the payload, or nil when the request was not signed by Meta.
    def self.parse(signed_request, secret: ENV["META_APP_SECRET"])
      return if secret.blank?

      encoded_signature, encoded_payload = signed_request.to_s.split(".", 2)
      return if encoded_signature.blank? || encoded_payload.blank?

      expected = OpenSSL::HMAC.digest("SHA256", secret, encoded_payload)
      return unless ActiveSupport::SecurityUtils.secure_compare(expected, Base64.urlsafe_decode64(encoded_signature))

      payload = JSON.parse(Base64.urlsafe_decode64(encoded_payload))
      payload if payload.is_a?(Hash)
    rescue ArgumentError, JSON::ParserError
      nil
    end
  end
end
