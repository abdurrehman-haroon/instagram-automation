require "test_helper"

module Workflow
  module Contacts
    class DetailExtractorTest < ActiveSupport::TestCase
      Message = Struct.new(:content, :payload) do
        def customer_text = content
      end
      Batch = Struct.new(:messages)

      test "reads a city sent together with a phone number" do
        {
          "Lahore, 03000000000" => "Lahore",
          "0300 0000000 khi" => "Karachi",
          "Mera number 0300, 0000000 hai, Lahore se." => "Lahore",
          "03-0000-00000 Lahore" => "Lahore",
          "Ali, house 5, Rahim Yar Khan 03000000000" => "Rahim Yar Khan",
          "لاہور 03000000000" => "Lahore"
        }.each do |text, city|
          details = extract(text)
          assert_equal city, details["city_value"], text
          assert_equal "+923000000000", details["phone_number"], text
        end
      end

      test "does not guess a city" do
        assert_nil extract("Do you deliver to Lahore?")["city_value"]
        assert_nil extract("from Lahore to Karachi 03000000000")["city_value"]
        assert_nil extract("03000000000")["city_value"]
      end

      test "accepts numbers from any country, however they are written" do
        {
          "+966500000000" => "+966500000000",
          "\u202A+966 50 000 0000\u202C" => "+966500000000",
          "+966\u00A050\u00A0000\u00A00000" => "+966500000000",
          "00966500000000" => "+966500000000",
          "+44 (7700) 900-000 is my whatsapp" => "+447700900000",
          "+1 202-555-0100" => "+12025550100",
          "+966 500000000 45 block D" => "+966500000000",
          "+966500000000\n45 block D" => "+966500000000",
          "my number is 966500000000" => "966500000000",
          "I want to order, 07700900000" => "07700900000",
          "971 50 000 0000" => "971500000000",
          "0092 300 0000000" => "+923000000000",
          "confirm order number 0300 0000000" => "+923000000000",
          "۰۳۰۰۰۰۰۰۰۰۰" => "+923000000000"
        }.each { |text, number| assert_equal number, extract(text)["phone_number"], text }
      end

      test "does not take other numbers for a phone number" do
        [
          "Rs 19,650", "1500, 2500, 3500", "house 45 street 12 block 7", "size 38 or 40", "2026-12-29 10:30",
          "https://www.example.co.uk/item/1234567890?id=12345678901", "example.co.uk/p/1234567890",
          "my order number is 1234567890", "tracking id: 1234567890", "PK00BANK0000001234567890", "123456"
        ].each { |text| assert_nil extract(text)["phone_number"], text }
      end

      private

      def extract(text)
        DetailExtractor.new(inbound_batch: Batch.new([ Message.new(text, {}) ])).call
      end
    end
  end
end
