class DashboardController < ApplicationController
  def show
    @instagram_account = InstagramAccount.singleton
    @post = Post.new(scheduled_at: 1.hour.from_now.change(sec: 0))
    @posts = Post.order(created_at: :desc).limit(10)
    @latest_metric = DailyMetric.order(recorded_on: :desc).first
    @recent_metrics = DailyMetric.order(recorded_on: :desc).limit(7)
  end
end
