class ExternalLogsController < ApplicationController
  def index
    @external_logs = ExternalLog.order(created_at: :desc).limit(200)
  end

  def show
    @external_log = ExternalLog.find(params[:id])
  end
end
