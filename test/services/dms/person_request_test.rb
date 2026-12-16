require "test_helper"

module Dms
  class PersonRequestTest < ActiveSupport::TestCase
    test "catches clear requests for a person in English, Roman Urdu and Urdu" do
      assert PersonRequest.asked?("Can I talk to a real person?")
      assert PersonRequest.asked?("admin se baat karni hai")
      assert PersonRequest.asked?("mujhe kisi insan se baat karwa dein")
      assert PersonRequest.asked?("کسی بندے سے بات کروا دیں")
    end

    test "single words in ordinary questions are not a request for a person" do
      assert_not PersonRequest.asked?("Need support with the size chart")
      assert_not PersonRequest.asked?("size ki help chahiye")
      assert_not PersonRequest.asked?("is this real personal leather?")
      assert_not PersonRequest.asked?(nil)
    end

    test "the reply is in the customer's language, English otherwise" do
      assert_equal PersonRequest::REPLIES["urdu"], PersonRequest.new.call(language: "urdu")["reply_text"]
      assert_equal PersonRequest::REPLIES["english"], PersonRequest.new.call(language: "other")["reply_text"]
      assert PersonRequest.new.call(language: "english").dig("facts", "wants_human")
    end
  end
end
