require "test_helper"

class CheckpointPlannerTest < ActiveSupport::TestCase
  test "selects the next incomplete goal using account flow order" do
    flow_definition = {
      "checkpoints" => [
        { "slug" => "capture_product_context" },
        { "slug" => "collect_phone" },
        { "slug" => "discuss_pricing" },
        { "slug" => "handoff" }
      ]
    }

    state = InstagramConversation.normalize_sales_checkpoint_state(
      "commercial_checkpoints" => {
        "product_context_captured" => true,
        "pricing_discussed" => false,
        "delivery_discussed" => false,
        "charges_discussed" => false,
        "purchase_intent_confirmed" => false
      },
      "buyer_details" => {
        "phone_number_collected" => false,
        "phone_number_value" => nil,
        "city_status" => "missing",
        "city_value" => nil
      }
    )

    goal = Conversations::CheckpointPlanner.new(
      checkpoint_state: state,
      flow_definition: flow_definition
    ).call

    assert_equal "collect_phone", goal
  end
end
