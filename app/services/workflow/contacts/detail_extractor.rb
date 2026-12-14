module Workflow
  module Contacts
    class DetailExtractor
      QUICK_REPLY_CITY_PREFIX = "CITY:".freeze
      # Only used for messages that also contain a phone number. Any other city still works when we ask for it.
      KNOWN_CITIES = {
        "Karachi" => %w[karachi khi کراچی],
        "Lahore" => %w[lahore lhr لاہور],
        "Islamabad" => [ "islamabad", "isb", "اسلام آباد" ],
        "Rawalpindi" => %w[rawalpindi pindi راولپنڈی],
        "Faisalabad" => [ "faisalabad", "فیصل آباد" ],
        "Multan" => %w[multan ملتان],
        "Peshawar" => %w[peshawar پشاور],
        "Gujranwala" => %w[gujranwala گوجرانوالہ],
        "Sialkot" => %w[sialkot سیالکوٹ],
        "Hyderabad" => [ "hyderabad", "حیدرآباد" ],
        "Quetta" => %w[quetta کوئٹہ],
        "Bahawalpur" => %w[bahawalpur بہاولپور],
        "Sargodha" => %w[sargodha سرگودھا],
        "Sukkur" => %w[sukkur سکھر],
        "Gujrat" => %w[gujrat گجرات],
        "Jhelum" => %w[jhelum جہلم],
        "Sahiwal" => %w[sahiwal ساہیوال],
        "Abbottabad" => [ "abbottabad", "ایبٹ آباد" ],
        "Mardan" => %w[mardan مردان],
        "Rahim Yar Khan" => [ "rahim yar khan", "رحیم یار خان" ],
        "Sheikhupura" => %w[sheikhupura شیخوپورہ],
        "Okara" => %w[okara اوکاڑہ],
        "Larkana" => %w[larkana لاڑکانہ]
      }.freeze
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
          "city_value" => resolved_city_value,
          "city_with_phone" => city_with_phone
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
        quick_reply_city || city_with_phone || explicit_city_value
      end

      # Skipped when two cities are named, because we cannot tell which one is theirs.
      def city_with_phone
        return @city_with_phone if defined?(@city_with_phone)

        cities = Array(inbound_batch.messages)
          .select { |message| extract_phone_numbers(message.content).any? }
          .flat_map { |message| known_cities_in(message.content) }
          .uniq
        @city_with_phone = cities.size == 1 ? cities.first : nil
      end

      def known_cities_in(text)
        KNOWN_CITIES.filter_map do |city, names|
          pattern = names.map { |name| Regexp.escape(name) }.join("|")
          city if text.to_s.match?(/(?<![[:alpha:]])(?:#{pattern})(?![[:alpha:]])/i)
        end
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

      def explicit_city_value
        matches = Array(inbound_batch.messages).filter_map do |message|
          extract_city_from_phrase(message.content)
        end.uniq

        return nil if matches.size != 1

        matches.first
      end

      def extract_city_from_phrase(text)
        input = text.to_s.strip
        return nil if input.blank?

        match = input.match(/(?:city\s*(?:is|:)?|from|in)\s+([a-z][a-z\s-]{1,40})/i)
        return nil unless match

        normalize_city(match[1])
      end

      def normalize_city(value)
        value.to_s.strip.squish.presence
      end
    end
  end
end
