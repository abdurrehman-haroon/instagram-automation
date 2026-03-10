class IncomingWebhooksController < ApplicationController
  def index
    @incoming_webhooks = IncomingWebhook.recent_first.limit(200)
  end

  def show
    @incoming_webhook = IncomingWebhook.find(params[:id])
  end
end
