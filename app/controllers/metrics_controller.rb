class MetricsController < ApplicationController
  def show
    @metrics = DailyMetric.order(recorded_on: :desc).limit(120)
  end
end
