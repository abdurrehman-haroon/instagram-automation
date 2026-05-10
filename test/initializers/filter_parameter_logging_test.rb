require "test_helper"

class FilterParameterLoggingTest < ActiveSupport::TestCase
  test "filters explicit meta token parameters" do
    filters = Rails.application.config.filter_parameters.map(&:to_s).join(" ")

    assert_includes filters, "access_token"
    assert_includes filters, "page_access_token"
    assert_includes filters, "fb_exchange_token"
    assert_includes filters, "signed_request"
  end
end
