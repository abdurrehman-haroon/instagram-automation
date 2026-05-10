require "test_helper"

module Meta
  class DataDeletionControllerTest < ActionDispatch::IntegrationTest
    test "requires signed request" do
      post "/meta/data_deletion"

      assert_response :bad_request
      assert_equal "signed_request is required", JSON.parse(response.body).fetch("error")
    end

    test "returns deletion status json" do
      post "/meta/data_deletion", params: { signed_request: "signed.payload" }

      assert_response :success
      body = JSON.parse(response.body)
      assert_match(%r{/data-deletion}, body.fetch("url"))
      assert_match(/\Ameta-data-deletion-[0-9a-f]+\z/, body.fetch("confirmation_code"))
    end
  end
end
