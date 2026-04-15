require "test_helper"

class CheckpointFlowResolverTest < ActiveSupport::TestCase
  test "returns the active account checkpoint flow when present" do
    account = create_connected_account!
    account.instagram_account_checkpoint_flows.delete_all

    account.instagram_account_checkpoint_flows.create!(
      name: "Secondary Flow",
      slug: "secondary_flow",
      is_active: false,
      definition: {
        checkpoints: [
          { slug: "capture_product_context", label: "Capture", description: "Capture", required_for_handoff: true, assistant_guidance: "Capture" },
          { slug: "handoff", label: "Handoff", description: "Handoff", required_for_handoff: false, assistant_guidance: "Handoff" }
        ]
      }
    )

    active_flow = account.instagram_account_checkpoint_flows.create!(
      name: "Primary Flow",
      slug: "primary_flow",
      is_active: true,
      definition: {
        checkpoints: [
          { slug: "capture_product_context", label: "Capture", description: "Capture", required_for_handoff: true, assistant_guidance: "Capture" },
          { slug: "handoff", label: "Handoff", description: "Handoff", required_for_handoff: false, assistant_guidance: "Handoff" }
        ]
      }
    )

    resolved = Conversations::CheckpointFlowResolver.new(account: account).call

    assert_equal active_flow.slug, resolved["slug"]
    assert_equal active_flow.name, resolved["name"]
    assert_equal "capture_product_context", resolved.dig("checkpoints", 0, "slug")
  end
end
