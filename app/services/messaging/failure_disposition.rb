module Messaging
  module FailureDisposition
    module_function

    def slug_for(error_message:)
      text = error_message.to_s.downcase
      return "permission_error" if text.include?("permission") || text.include?("capability")
      return "token_error" if text.include?("token") || text.include?("oauth") || text.include?("api key")
      return "rate_limit" if text.include?("rate") || text.include?("throttle") || text.include?("resource_exhausted") || text.include?("overloaded") || text.include?("429")
      return "network_error" if text.include?("timeout") || text.include?("network") || text.include?("connection") || text.include?("unreachable")

      "unknown_error"
    end
  end
end

