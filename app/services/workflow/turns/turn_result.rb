module Workflow
  module Turns
    TurnResult = Struct.new(
      :batch,
      :flow_definition,
      :conversation_policy,
      :messaging_policy,
      :llm_result,
      :checkpoint_state,
      :eligibility,
      :enforcer,
      keyword_init: true
    )
  end
end
