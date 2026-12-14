module Config
  class QuickRepliesController < ApplicationController
    before_action :set_quick_reply, only: %i[edit update destroy]

    def index
      @quick_replies = DmQuickReply.order(:moment, :position, :id)
      @enabled = DmSetting.current.quick_replies_enabled
    end

    def new
      @quick_reply = DmQuickReply.new(moment: params[:moment].presence_in(DmQuickReply::MOMENTS) || DmQuickReply::MOMENTS.first)
    end

    def create
      @quick_reply = DmQuickReply.new(quick_reply_params)
      if @quick_reply.save
        redirect_to config_quick_replies_path, notice: "Button added."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @quick_reply.update(quick_reply_params)
        redirect_to config_quick_replies_path, notice: "Button saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @quick_reply.destroy!
      redirect_to config_quick_replies_path, notice: "Button deleted."
    end

    def toggle_all
      settings = DmSetting.current
      settings.update!(quick_replies_enabled: !settings.quick_replies_enabled)
      redirect_to config_quick_replies_path, notice: settings.quick_replies_enabled ? "Buttons are on." : "Buttons are off."
    end

    private

    def set_quick_reply
      @quick_reply = DmQuickReply.find(params[:id])
    end

    def quick_reply_params
      permitted = params.require(:dm_quick_reply).permit(:moment, :action, :value, :position, :active,
        titles: DmQuickReply::LANGUAGES, reply_texts: DmQuickReply::LANGUAGES)
      # Only change what the form sent. Empty boxes mean "not set".
      permitted[:value] = permitted[:value].presence if permitted.key?(:value)
      %i[titles reply_texts].each do |key|
        permitted[key] = permitted[key].to_h.transform_values(&:strip).compact_blank if permitted.key?(key)
      end
      permitted
    end
  end
end
