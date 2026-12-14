# The single row of settings for how the bot handles DMs. Defaults live in the table.
class DmSetting < ApplicationRecord
  validates :reply_wait_short_seconds, :reply_wait_seconds, :reply_wait_long_seconds, :reply_wait_max_seconds,
    :ai_replies_per_hour, :voice_note_max_megabytes, :follow_up_after_ask_minutes, :follow_up_after_product_minutes,
    numericality: { only_integer: true, greater_than: 0 }
  validates :ai_models, :voice_models, presence: true
  validates :quiet_hours_start, :quiet_hours_end, inclusion: { in: 0..23 }

  def self.current
    find_by(id: 1) || create_or_find_by!(id: 1)
  end
end
