class DispositionsController < ApplicationController
  before_action :set_disposition, only: %i[edit update]

  def index
    @dispositions = Disposition.includes(:status).order(:status_id, :position, :id)
  end

  def new
    @disposition = Disposition.new
  end

  def create
    @disposition = Disposition.new(disposition_params)
    if @disposition.save
      redirect_to dispositions_path, notice: "Disposition created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @disposition.update(disposition_params)
      redirect_to dispositions_path, notice: "Disposition updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def set_disposition
    @disposition = Disposition.find(params[:id])
  end

  def disposition_params
    params.require(:disposition).permit(:status_id, :name, :slug, :position, :is_active)
  end
end
