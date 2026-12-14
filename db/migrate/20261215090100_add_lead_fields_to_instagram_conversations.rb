class AddLeadFieldsToInstagramConversations < ActiveRecord::Migration[8.1]
  def change
    add_column :instagram_conversations, :lead_level, :string
    add_column :instagram_conversations, :follow_up_sent_at, :datetime
    add_check_constraint :instagram_conversations, "lead_level IN ('interested', 'contactable', 'ready')",
      name: "instagram_conversations_lead_level"
  end
end
