class CreateDailyMetrics < ActiveRecord::Migration[8.0]
  def change
    create_table :daily_metrics do |t|
      t.date :recorded_on, null: false
      t.integer :followers_count
      t.integer :media_count
      t.jsonb :payload, default: {}, null: false

      t.timestamps
    end

    add_index :daily_metrics, :recorded_on, unique: true
  end
end
