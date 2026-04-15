require "test_helper"

class PolicyResolverTest < ActiveSupport::TestCase
  test "uses defaults when no policy rows exist" do
    PromptProfile.delete_all
    ConversationPolicy.delete_all
    MessagingPolicy.delete_all

    resolver = Instagram::Policies::PolicyResolver.new
    prompt = resolver.prompt_profile
    conversation = resolver.conversation_policy(flow_slug: "default_buyer_flow")
    messaging = resolver.messaging_policy

    assert_equal "defaults", prompt.source
    assert_equal 10, prompt.data["max_context_messages"]
    assert_equal "defaults", conversation.source
    assert_equal "live", messaging.data["default_send_mode"]
  end

  test "prefers flow-specific conversation policy over default" do
    ConversationPolicy.delete_all
    ConversationPolicy.create!(
      key: "default",
      flow_slug: nil,
      version: 1,
      mode: "hybrid_soft_gate",
      is_active: true,
      policy: { "goal_reply_overrides" => { "discuss_pricing" => "default pricing text" } }
    )
    ConversationPolicy.create!(
      key: "default",
      flow_slug: "vip_flow",
      version: 1,
      mode: "strict_gate",
      is_active: true,
      policy: { "goal_reply_overrides" => { "discuss_pricing" => "vip pricing text" } }
    )

    resolved = Instagram::Policies::PolicyResolver.new.conversation_policy(flow_slug: "vip_flow")
    assert_equal "db", resolved.source
    assert_equal "vip pricing text", resolved.data.dig("goal_reply_overrides", "discuss_pricing")
  end
end
