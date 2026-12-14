require "test_helper"

module MetaGraph
  class ClientTest < ActiveSupport::TestCase
    Response = Struct.new(:parsed_response, :success?, :message)

    test "classifies errors from Meta" do
      assert_instance_of TransientError, error_for(:post) { failure(4) }
      assert_instance_of Error, error_for(:post) { failure(10) }
      assert error_for(:post) { failure(190) }.token?
    end

    test "does not treat a send that may have arrived as safe to retry" do
      assert_instance_of Error, error_for(:post) { raise Net::ReadTimeout }
      assert_instance_of TransientError, error_for(:get) { raise Net::ReadTimeout }
      assert_instance_of TransientError, error_for(:post) { raise Net::OpenTimeout }
    end

    private

    def error_for(method, &block)
      Client.stub(method, ->(*) { block.call }) do
        assert_raises(Error) { Client.new(access_token: "t").public_send(method, "/me") }
      end
    end

    def failure(code)
      Response.new({ "error" => { "message" => "nope", "code" => code } }, false, "Bad Request")
    end
  end
end
