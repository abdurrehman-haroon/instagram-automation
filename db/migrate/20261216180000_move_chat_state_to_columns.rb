# What the bot remembers about a chat moves from the conversation_state JSON into typed columns.
# The keys that were only worked out from others (routing_status, human_review_recommended,
# ready_for_human_followup) or never read (conversation_kind) are dropped. The language lives on the contact.
class MoveChatStateToColumns < ActiveRecord::Migration[8.1]
  STAGES = %w[new_or_unclear needs_product_reference needs_buyer_intent needs_phone needs_city needs_address
    has_product_reference ready_for_human soft_closed].freeze
  ASKABLE = %w[product more_items phone city address].freeze

  def up
    change_table :instagram_conversations, bulk: true do |t|
      t.string :stage, null: false, default: "new_or_unclear"
      t.string :refused, array: true, null: false, default: []
      t.jsonb :ask_counts, null: false, default: {}
      t.string :last_asked
      t.boolean :inappropriate_quiet, null: false, default: false
    end

    execute <<~SQL
      UPDATE instagram_conversations SET
        stage = CASE WHEN conversation_state->>'stage' IN (#{quoted(STAGES)}) THEN conversation_state->>'stage' ELSE 'new_or_unclear' END,
        refused = COALESCE(ARRAY(SELECT jsonb_array_elements_text(
          CASE WHEN jsonb_typeof(conversation_state->'refused') = 'array' THEN conversation_state->'refused' ELSE '[]'::jsonb END)), '{}'),
        ask_counts = CASE WHEN jsonb_typeof(conversation_state->'ask_counts') = 'object' THEN conversation_state->'ask_counts' ELSE '{}'::jsonb END,
        last_asked = CASE WHEN conversation_state->>'last_asked' IN (#{quoted(ASKABLE)}) THEN conversation_state->>'last_asked' END,
        inappropriate_quiet = COALESCE((conversation_state->>'inappropriate_quiet')::boolean, false)
    SQL
    execute <<~SQL
      UPDATE instagram_contacts SET language = instagram_conversations.conversation_state->>'language'
      FROM instagram_conversations
      WHERE instagram_conversations.instagram_contact_id = instagram_contacts.id
        AND instagram_contacts.language IS NULL
        AND instagram_conversations.conversation_state->>'language' IN ('english', 'urdu', 'roman_urdu')
    SQL

    add_check_constraint :instagram_conversations, "stage IN (#{quoted(STAGES)})", name: "instagram_conversations_stage"
    add_check_constraint :instagram_conversations, "last_asked IN (#{quoted(ASKABLE)})", name: "instagram_conversations_last_asked"
    remove_column :instagram_conversations, :conversation_state
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def quoted(values)
    values.map { |value| connection.quote(value) }.join(", ")
  end
end
