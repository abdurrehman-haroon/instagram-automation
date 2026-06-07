class AddInstagramContactToInstagramComments < ActiveRecord::Migration[8.0]
  def change
    add_reference :instagram_comments, :instagram_contact, foreign_key: true, null: true
  end
end
