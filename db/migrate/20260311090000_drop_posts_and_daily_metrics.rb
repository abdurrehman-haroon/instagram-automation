class DropPostsAndDailyMetrics < ActiveRecord::Migration[8.0]
  def up
    drop_table :posts, if_exists: true
    drop_table :daily_metrics, if_exists: true
  end

  def down
    create_table :posts do |t|
      t.string :image_url, null: false
      t.text :caption, null: false
      t.datetime :scheduled_at, null: false
      t.datetime :published_at
      t.text :publish_error
      t.timestamps
    end

    add_index :posts, :scheduled_at
    add_index :posts, :published_at

    create_table :daily_metrics do |t|
      t.date :recorded_on, null: false
      t.integer :followers_count, null: false, default: 0
      t.integer :media_count, null: false, default: 0
      t.jsonb :payload, null: false, default: {}
      t.timestamps
    end

    add_index :daily_metrics, :recorded_on, unique: true
  end
end
