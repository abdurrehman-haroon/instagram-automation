require "test_helper"

module Workflow
  class LinkQualityEvaluatorTest < ActiveSupport::TestCase
    test "knows UK shops by their address" do
      %w[https://www.example.co.uk/p https://uk.example.com/p/1 https://example.com/uk/en/bag https://www.example.com/en-gb/bag https://www.boots.com/x].each do |url|
        assert LinkQualityEvaluator.uk_shop?(url), url
      end
      %w[https://en.example.com/p/1 https://example.com/us/bag https://example.com/ukulele https://duke.example.com/x].each do |url|
        assert_not LinkQualityEvaluator.uk_shop?(url), url
      end
    end
  end
end
