class RenameInstagramCommentRepliesToInstagramCommentsAndAddRole < ActiveRecord::Migration[8.0]
  def change
    rename_table :instagram_comment_replies, :instagram_comments

    add_column :instagram_comments, :role, :string, null: false, default: "customer"
    add_index :instagram_comments, :role
  end
end

