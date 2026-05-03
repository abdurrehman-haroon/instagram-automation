class StatusesController < ApplicationController
  before_action :set_status, only: %i[edit update]

  def index
    @statuses = Status.order(:statusable_type, :position, :id)
  end

  def new
    @status = Status.new
  end

  def create
    @status = Status.new(status_params)
    if @status.save
      redirect_to statuses_path, notice: "Status created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @status.update(status_params)
      redirect_to statuses_path, notice: "Status updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def set_status
    @status = Status.find(params[:id])
  end

  def status_params
    params.require(:status).permit(:name, :slug, :statusable_type, :position, :requires_disposition)
  end
end
