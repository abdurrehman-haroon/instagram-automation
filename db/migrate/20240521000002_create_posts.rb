class CreatePosts < ActiveRecord::Migration[8.0]
  def change
    create_table :posts do |t|
      t.string :image_url, null: false
      t.text :caption
      t.datetime :scheduled_at, null: false
      t.datetime :published_at
      t.text :publish_error

      t.timestamps
    end

    add_index :posts, :scheduled_at
    add_index :posts, :published_at
  end
end
