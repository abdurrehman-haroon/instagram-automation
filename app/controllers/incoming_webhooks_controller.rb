class IncomingWebhooksController < ApplicationController
  def index
    @incoming_webhooks = IncomingWebhook.order(received_at: :desc, created_at: :desc)
    @incoming_webhooks = @incoming_webhooks.where(source: params[:source]) if params[:source].present?
    @incoming_webhooks = @incoming_webhooks.where(event_type: params[:event_type]) if params[:event_type].present?
    @incoming_webhooks = @incoming_webhooks.where(signature_valid: ActiveModel::Type::Boolean.new.cast(params[:signature_valid])) if params[:signature_valid].present?
    @incoming_webhooks = @incoming_webhooks.where(sender_id: params[:sender_id]) if params[:sender_id].present?
    @incoming_webhooks = @incoming_webhooks.where(message_id: params[:message_id]) if params[:message_id].present?
    if (from_time = parse_date_param(params[:from]))
      @incoming_webhooks = @incoming_webhooks.where("received_at >= ?", from_time.beginning_of_day)
    end
    if (to_time = parse_date_param(params[:to]))
      @incoming_webhooks = @incoming_webhooks.where("received_at <= ?", to_time.end_of_day)
    end
    @incoming_webhooks = @incoming_webhooks.limit(200)
  end

  def show
    @incoming_webhook = IncomingWebhook.find(params[:id])
    @related_message = InstagramMessage.find_by(platform_message_id: @incoming_webhook.message_id)
  end

  private

  def parse_date_param(value)
    return nil if value.blank?

    Time.zone.parse(value)
  rescue ArgumentError, TypeError
    nil
  end
end
