module Config
  class DmSettingsController < ApplicationController
    def edit
      @settings = DmSetting.current
    end

    def update
      @settings = DmSetting.current
      if @settings.update(settings_params)
        redirect_to edit_config_dm_settings_path, notice: "DM settings saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    LIST_FIELDS = %i[ai_models voice_models assistant_rules other_page_topics].freeze

    def settings_params
      permitted = params.require(:dm_setting).permit(
        :send_replies, :comment_private_replies,
        :reply_wait_short_seconds, :reply_wait_seconds, :reply_wait_long_seconds, :reply_wait_max_seconds,
        :ai_replies_per_hour, :max_context_messages, :follow_up_enabled, :follow_up_after_ask_minutes,
        :follow_up_after_product_minutes, :quiet_hours_start, :quiet_hours_end, :time_zone,
        :voice_notes_enabled, :voice_note_max_megabytes, :quick_replies_enabled, :other_page_username, :vision_model, *LIST_FIELDS
      )
      # Lists are edited one item per line.
      LIST_FIELDS.each do |field|
        permitted[field] = permitted[field].to_s.lines.map(&:strip).compact_blank if permitted.key?(field)
      end
      permitted
    end
  end
end
