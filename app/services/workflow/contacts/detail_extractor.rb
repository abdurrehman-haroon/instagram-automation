module Workflow
  module Contacts
    class DetailExtractor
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
      # A Pakistani mobile. Digit groups may be split by spaces, dashes, or the commas and dots a voice note transcript adds.
      PAKISTANI_MOBILE = /
        (?<!\d)
        (?:
          (?:\+|00)?92[\s,.-]*3(?:[\s,.-]*\d){9}|
          0[\s,.-]*3(?:[\s,.-]*\d){9}
        )
        (?!\d)
      /x
      # Any other number with a country code: +966500000000, 00966 500000000 or +44 (7700) 900-000.
      # The first two forms stop at the end of the number, so a house number after it is not added to it.
      WITH_COUNTRY_CODE = /
        (?<![[:alnum:]])(?:\+|00)
        (?:
          \d{8,15}|
          \d{1,4}[ .-]\d{7,12}|
          \d(?:[ .()-]{0,2}\d){7,14}
        )
        (?!\d)
      /x
      # A number written as one run of digits, such as 966500000000 or 07700900000.
      DIGITS_ONLY = /(?<![[:alnum:]])\d{10,15}(?![[:alnum:]])/
      # A whole message that is only a number, however it is spaced.
      WHOLE_MESSAGE = /\A\s*\(?\d(?:[ .()-]{0,2}\d){8,14}\s*\z/
      LINK = %r{https?://\S+|www\.\S+|[a-z0-9-]+\.[a-z]{2,}/\S*}i
      # A long number the customer names as something else.
      OTHER_NUMBER = /\b(?:(?:order|tracking|parcel)\s*(?:number|no|id|\#)|account(?:\s+(?:number|no))?|iban|cnic)[\s.:\#]*(?:is\s+|hai\s+)?\d+/i

      def initialize(inbound_batch:)
        @inbound_batch = inbound_batch
      end

      def call
        messages = Array(inbound_batch.messages)
        numbers = messages.flat_map { |message| phone_numbers_in(message.customer_text) }.uniq

        # A city counts only in a message that also has a phone number, and is skipped when two cities are named,
        # because we cannot tell which one is theirs.
        messages_with_number = messages.select { |message| phone_numbers_in(message.customer_text).any? }
        cities = messages_with_number.flat_map { |message| known_cities_in(message.customer_text) }.uniq

        {
          # With two numbers we can't tell which one is theirs.
          "phone_number" => (numbers.first if numbers.one?),
          "city_value" => (cities.first if cities.one?)
        }
      end

      private

      attr_reader :inbound_batch

      def phone_numbers_in(text)
        text = with_plain_characters(text).gsub(LINK, " ")
        numbers = text.scan(PAKISTANI_MOBILE)
        text = text.gsub(PAKISTANI_MOBILE, " ")
        numbers += text.scan(WITH_COUNTRY_CODE)
        text = text.gsub(WITH_COUNTRY_CODE, " ").gsub(OTHER_NUMBER, " ")
        numbers += text.match?(WHOLE_MESSAGE) ? [ text ] : text.scan(DIGITS_ONLY)

        numbers.map { |number| normalized(number) }.uniq
      end

      # Numbers copied from a contact come with invisible direction marks and special spaces and dashes,
      # and some keyboards type Urdu or Arabic digits.
      def with_plain_characters(text)
        text = text.to_s.gsub(/\p{Cf}/, "")
        text = text.gsub(/[\u00A0\u202F]/, " ").gsub(/[\u2010\u2011\u2013]/, "-")
        text.tr("۰-۹", "0-9").tr("٠-٩", "0-9")
      end

      # Pakistani mobiles are saved as +923…, and others as +<country code>…, or as typed when they have no country code.
      def normalized(number)
        digits = number.gsub(/\D/, "")
        return "+92#{digits[1..]}" if digits.match?(/\A03\d{9}\z/)
        return "+#{digits.delete_prefix("00")}" if number.start_with?("+", "00") || digits.match?(/\A923\d{9}\z/)

        digits
      end

      def known_cities_in(text)
        KNOWN_CITIES.filter_map do |city, names|
          pattern = names.map { |name| Regexp.escape(name) }.join("|")
          city if text.to_s.match?(/(?<![[:alpha:]])(?:#{pattern})(?![[:alpha:]])/i)
        end
      end
    end
  end
end
