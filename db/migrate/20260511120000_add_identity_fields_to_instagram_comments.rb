class AddIdentityFieldsToInstagramComments < ActiveRecord::Migration[8.0]
  def change
    change_table :instagram_comments, bulk: true do |t|
      t.string :platform_comment_id
      t.string :media_id
      t.string :parent_comment_id
      t.string :commenter_id
      t.string :commenter_username
      t.text :comment_text
    end

    add_index :instagram_comments, :platform_comment_id
    add_index :instagram_comments, :media_id
    add_index :instagram_comments, :parent_comment_id
    add_index :instagram_comments, :commenter_id
    add_index :instagram_comments, :commenter_username
  end
end
