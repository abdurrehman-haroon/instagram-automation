# The single row of settings for how the bot handles DMs. Defaults live in the table.
class DmSetting < ApplicationRecord
  validates :reply_wait_short_seconds, :reply_wait_seconds, :reply_wait_long_seconds, :reply_wait_max_seconds,
    :ai_replies_per_hour, :voice_note_max_megabytes, :max_context_messages, :follow_up_after_ask_minutes, :follow_up_after_product_minutes,
    numericality: { only_integer: true, greater_than: 0 }
  validates :ai_models, :voice_models, :vision_models, presence: true
  validate :model_names_name_their_provider
  validates :quiet_hours_start, :quiet_hours_end, inclusion: { in: 0..23 }

  def self.current
    find_by(id: 1) || create_or_find_by!(id: 1)
  end

  # INSTAGRAM_SEND_REPLIES=false stops all sending, whatever is saved here. Unsent replies are saved as drafts.
  def send_replies?
    send_replies && ActiveModel::Type::Boolean.new.cast(ENV["INSTAGRAM_SEND_REPLIES"].presence || "true")
  end

  def comment_private_replies?
    send_replies? && comment_private_replies
  end

  private

  def model_names_name_their_provider
    %i[ai_models voice_models vision_models].each do |field|
      wrong = Array(self[field]).grep_v(Ai::LlmFactory::MODEL_NAME)
      errors.add(field, "must be written as provider:model, with provider #{Ai::LlmFactory::PROVIDERS.keys.join(" or ")}: #{wrong.join(", ")}") if wrong.any?
    end
  end
end
