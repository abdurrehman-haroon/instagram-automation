module Messaging
  module Delivery
    class QuickReplyBuilder
      CITY_OPTIONS = Workflow::Contacts::DetailExtractor::CITY_OPTIONS.freeze
      CITY_PAYLOAD_PREFIX = Workflow::Contacts::DetailExtractor::QUICK_REPLY_CITY_PREFIX

      def city_collection
        CITY_OPTIONS.map do |city|
          {
            "content_type" => "text",
            "title" => city,
            "payload" => "#{CITY_PAYLOAD_PREFIX}#{city}"
          }
        end
      end
    end
  end
end
