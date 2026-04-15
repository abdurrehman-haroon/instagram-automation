account = InstagramAccount.singleton
account.save! unless account.persisted?

seed_definition = {
  "checkpoints" => [
    {
      "slug" => "capture_product_context",
      "label" => "Capture product context",
      "description" => "Confirm which product the customer wants from a shared Instagram item or an external link.",
      "required_for_handoff" => true,
      "assistant_guidance" => "If the product reference is still unclear, ask the customer to confirm the exact item before moving to pricing.",
      "quick_reply_enabled" => false,
      "follow_up_text" => nil
    },
    {
      "slug" => "discuss_pricing",
      "label" => "Discuss pricing",
      "description" => "Cover pricing expectations or explain that final pricing will be confirmed by the team.",
      "required_for_handoff" => true,
      "assistant_guidance" => "Once product context is clear, make sure pricing is addressed before moving forward.",
      "quick_reply_enabled" => false,
      "follow_up_text" => nil
    },
    {
      "slug" => "discuss_delivery",
      "label" => "Discuss delivery",
      "description" => "Cover delivery timing or shipping expectations at a practical level.",
      "required_for_handoff" => true,
      "assistant_guidance" => "Collect or confirm delivery timing expectations after pricing is handled.",
      "quick_reply_enabled" => false,
      "follow_up_text" => nil
    },
    {
      "slug" => "discuss_charges",
      "label" => "Discuss charges",
      "description" => "Explain shipping, customs, duties, or other charges as far as policy allows.",
      "required_for_handoff" => true,
      "assistant_guidance" => "Make sure charges, customs, or related costs are addressed before asking for order confirmation.",
      "quick_reply_enabled" => false,
      "follow_up_text" => nil
    },
    {
      "slug" => "confirm_purchase_intent",
      "label" => "Confirm purchase intent",
      "description" => "Confirm that the customer wants to proceed with buying.",
      "required_for_handoff" => true,
      "assistant_guidance" => "Ask for a clear proceed-to-order confirmation once commercial details are covered.",
      "quick_reply_enabled" => false,
      "follow_up_text" => nil
    },
    {
      "slug" => "collect_phone",
      "label" => "Collect phone number",
      "description" => "Collect the customer's phone number for order follow-up.",
      "required_for_handoff" => true,
      "assistant_guidance" => "Only ask for the phone number after the customer has clear purchase intent.",
      "quick_reply_enabled" => false,
      "follow_up_text" => nil
    },
    {
      "slug" => "collect_city",
      "label" => "Collect city",
      "description" => "Collect the customer's city for fulfillment follow-up.",
      "required_for_handoff" => true,
      "assistant_guidance" => "Once the phone number is available, ask for the city and use quick replies when available.",
      "quick_reply_enabled" => true,
      "follow_up_text" => "If the city is not listed, the human team can collect the exact location later."
    },
    {
      "slug" => "handoff",
      "label" => "Human handoff",
      "description" => "Hand the conversation to a human once the buyer details are complete and the customer is ready.",
      "required_for_handoff" => false,
      "assistant_guidance" => "Only move to handoff when all required checkpoints are complete and the customer is ready.",
      "quick_reply_enabled" => false,
      "follow_up_text" => nil
    }
  ]
}

existing_active_flows = account.instagram_account_checkpoint_flows.active.where.not(slug: InstagramAccountCheckpointFlow::DEFAULT_SLUG)
existing_active_flows.update_all(is_active: false) if existing_active_flows.exists?

flow = account.instagram_account_checkpoint_flows.find_or_initialize_by(slug: InstagramAccountCheckpointFlow::DEFAULT_SLUG)
flow.name = InstagramAccountCheckpointFlow::DEFAULT_NAME
flow.is_active = true
flow.definition = seed_definition
flow.save!
