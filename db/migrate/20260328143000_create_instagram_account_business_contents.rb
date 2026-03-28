class CreateInstagramAccountBusinessContents < ActiveRecord::Migration[8.0]
  def change
    create_table :instagram_account_business_contents do |t|
      t.references :instagram_account, null: false, foreign_key: true, index: { unique: true }
      t.jsonb :profile, null: false, default: {}
      t.jsonb :faq_entries, null: false, default: []
      t.jsonb :policy_entries, null: false, default: []
      t.timestamps
    end
  end
end
