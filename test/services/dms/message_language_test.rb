require "test_helper"

module Dms
  class MessageLanguageTest < ActiveSupport::TestCase
    test "Urdu script is Urdu" do
      assert_equal "urdu", MessageLanguage.guess("یہ کتنے کا ہے؟")
    end

    test "Roman Urdu words win over English words" do
      assert_equal "roman_urdu", MessageLanguage.guess("price kya hai bhai?")
    end

    test "plain English is English" do
      assert_equal "english", MessageLanguage.guess("Hi, what are your delivery charges for Lahore?")
    end

    test "words that don't tell leave it to the AI" do
      assert_nil MessageLanguage.guess("Lahore")
      assert_nil MessageLanguage.guess("")
    end
  end
end
