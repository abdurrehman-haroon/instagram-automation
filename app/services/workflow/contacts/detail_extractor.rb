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
      # Digit groups may be split by spaces, dashes, or the commas and dots a voice note transcript adds.
      PHONE_REGEX = /
        (?<!\d)
        (?:
          \+92[\s,.-]*3(?:[\s,.-]*\d){9}|
          92[\s,.-]*3(?:[\s,.-]*\d){9}|
          0[\s,.-]*3(?:[\s,.-]*\d){9}
        )
        (?!\d)
      /x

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
        numbers = text.to_s.scan(PHONE_REGEX).map do |candidate|
          digits = candidate.gsub(/\D/, "")
          if digits.match?(/\A03\d{9}\z/)
            "+92#{digits[1..]}"
          elsif digits.match?(/\A923\d{9}\z/)
            "+#{digits}"
          end
        end
        numbers.compact.uniq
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
