class CreateInstagramCommentReplies < ActiveRecord::Migration[8.0]
  def change
    create_table :instagram_comment_replies do |t|
      t.string :comment_id, null: false
      t.references :incoming_webhook, foreign_key: true
      t.references :status, null: false, foreign_key: true
      t.references :disposition, foreign_key: true
      t.references :external_log, foreign_key: true
      t.text :reply_text
      t.timestamps
    end

    add_index :instagram_comment_replies, :comment_id, unique: true
  end
end

