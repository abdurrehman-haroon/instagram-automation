require "test_helper"

module Messaging
  class HumanEscalationDetectorTest < ActiveSupport::TestCase
    test "matches english human escalation phrases" do
      assert HumanEscalationDetector.matches?("Can I talk to a real person?")
      assert HumanEscalationDetector.matches?("Need support please")
    end

    test "matches roman urdu human escalation phrases" do
      assert HumanEscalationDetector.matches?("admin se baat karni hai")
      assert HumanEscalationDetector.matches?("koi banda help kar de")
    end

    test "does not match blank text" do
      assert_not HumanEscalationDetector.matches?("")
      assert_not HumanEscalationDetector.matches?(nil)
    end
  end
end
