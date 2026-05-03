class StatusTransitionsController < ApplicationController
  def index
    @status_transitions = StatusTransition.includes(:from_status, :to_status, :from_disposition, :to_disposition)
      .order(created_at: :desc)
      .limit(300)
  end

  def show
    @status_transition = StatusTransition.includes(:from_status, :to_status, :from_disposition, :to_disposition).find(params[:id])
  end
end
