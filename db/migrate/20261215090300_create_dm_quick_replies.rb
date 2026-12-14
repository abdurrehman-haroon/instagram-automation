class CreateDmQuickReplies < ActiveRecord::Migration[8.1]
  def change
    # Buttons shown under a DM reply. Code decides when (moment); these rows decide what they say and do.
    create_table :dm_quick_replies do |t|
      t.string :moment, null: false
      t.string :action, null: false
      t.jsonb :titles, null: false, default: {}
      t.jsonb :reply_texts, null: false, default: {}
      t.string :value
      t.integer :position, null: false, default: 0
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :dm_quick_replies, %i[moment position]
  end
end
