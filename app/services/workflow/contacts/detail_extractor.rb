module Workflow
  module Contacts
    class DetailExtractor
    CITY_OPTIONS = [
      "Karachi",
      "Lahore",
      "Islamabad",
      "Rawalpindi",
      "Faisalabad",
      "Multan",
      "Peshawar",
      "Gujranwala",
      "Sialkot",
      "Hyderabad",
      "Quetta",
      "Other"
    ].freeze

    QUICK_REPLY_CITY_PREFIX = "CITY:".freeze
    PHONE_REGEX = /
      (?<!\d)
      (?:
        \+92[\s-]*3\d(?:[\s-]*\d){8}|
        92[\s-]*3\d(?:[\s-]*\d){8}|
        0[\s-]*3\d(?:[\s-]*\d){8}
      )
      (?!\d)
    /x

    def initialize(inbound_batch:)
      @inbound_batch = inbound_batch
    end

    def call
      {
        "phone_number" => resolved_phone_number,
        "phone_number_collected" => resolved_phone_number.present?,
        "phone_number_ambiguous" => phone_number_ambiguous?,
        "city_value" => resolved_city_value,
        "city_status" => resolved_city_status
      }
    end

    private

    attr_reader :inbound_batch

    def resolved_phone_number
      return nil if phone_number_ambiguous?
      return nil unless phone_numbers.size == 1

      phone_numbers.first
    end

    def phone_number_ambiguous?
      per_message_phone_numbers.any? { |numbers| numbers.size > 1 } || phone_numbers.size > 1
    end

    def phone_numbers
      @phone_numbers ||= per_message_phone_numbers.flatten.uniq
    end

    def per_message_phone_numbers
      @per_message_phone_numbers ||= Array(inbound_batch.messages).map do |message|
        extract_phone_numbers(message.content)
      end
    end

    def extract_phone_numbers(text)
      text.to_s.scan(PHONE_REGEX).filter_map { |candidate| normalize_phone_number(candidate) }.uniq
    end

    def normalize_phone_number(value)
      digits = value.to_s.gsub(/\D/, "")

      case digits
      when /\A03\d{9}\z/
        "+92#{digits[1..]}"
      when /\A923\d{9}\z/
        "+#{digits}"
      else
        nil
      end
    end

    def resolved_city_value
      quick_reply_city || text_city_match
    end

    def resolved_city_status
      city = resolved_city_value
      return "missing" if city.blank?
      return "other" if city == "Other"

      "collected"
    end

    def quick_reply_city
      @quick_reply_city ||= begin
        payloads = Array(inbound_batch.messages).filter_map do |message|
          message.payload.dig("message", "quick_reply", "payload").presence
        end.uniq
        return nil if payloads.size != 1

        payload = payloads.first.to_s
        return nil unless payload.start_with?(QUICK_REPLY_CITY_PREFIX)

        normalize_city(payload.delete_prefix(QUICK_REPLY_CITY_PREFIX))
      end
    end

    def text_city_match
      matches = Array(inbound_batch.messages).flat_map do |message|
        find_cities_in_text(message.content)
      end.uniq

      return nil if matches.size != 1

      matches.first
    end

    def find_cities_in_text(text)
      haystack = text.to_s.downcase
      CITY_OPTIONS.filter_map do |city|
        next unless haystack.match?(/\b#{Regexp.escape(city.downcase)}\b/)

        city
      end
    end

    def normalize_city(value)
      CITY_OPTIONS.find { |city| city.casecmp?(value.to_s.strip) }
    end
    end
  end
end
