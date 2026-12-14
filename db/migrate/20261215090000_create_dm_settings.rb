class CreateDmSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :dm_settings do |t|
      t.integer :reply_wait_short_seconds, null: false, default: 2
      t.integer :reply_wait_seconds, null: false, default: 4
      t.integer :reply_wait_long_seconds, null: false, default: 8
      t.integer :reply_wait_max_seconds, null: false, default: 15
      t.integer :ai_replies_per_hour, null: false, default: 20
      # Tried in this order. When Groq rate-limits one, the next is used until it is free again.
      t.string :ai_models, array: true, null: false,
        default: [ "openai/gpt-oss-120b", "openai/gpt-oss-20b", "qwen/qwen3.8-27b" ]
      t.boolean :voice_notes_enabled, null: false, default: true
      t.string :voice_models, array: true, null: false, default: [ "whisper-large-v3-turbo", "whisper-large-v3" ]
      # Bigger files are not transcribed. About 3 minutes of speech; Groq allows 30 minutes an hour per model.
      t.integer :voice_note_max_megabytes, null: false, default: 3
      t.boolean :quick_replies_enabled, null: false, default: true
      t.boolean :follow_up_enabled, null: false, default: true
      t.integer :follow_up_after_ask_minutes, null: false, default: 120
      t.integer :follow_up_after_product_minutes, null: false, default: 240
      t.integer :quiet_hours_start, null: false, default: 22
      t.integer :quiet_hours_end, null: false, default: 10
      t.string :time_zone, null: false, default: "Asia/Karachi"
      t.timestamps

      # There is exactly one row of settings.
      t.check_constraint "id = 1", name: "dm_settings_single_row"
    end
  end
end
