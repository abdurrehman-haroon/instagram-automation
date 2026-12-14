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
          assert_equal city, details["city_with_phone"], text
          assert_equal city, details["city_value"], text
          assert_equal "+923000000000", details["phone_number"], text
        end
      end

      test "does not guess a city" do
        assert_nil extract("Do you deliver to Lahore?")["city_with_phone"]
        assert_nil extract("from Lahore to Karachi 03000000000")["city_with_phone"]
        assert_nil extract("03000000000")["city_with_phone"]
      end

      private

      def extract(text)
        DetailExtractor.new(inbound_batch: Batch.new([ Message.new(text, {}) ])).call
      end
    end
  end
end
