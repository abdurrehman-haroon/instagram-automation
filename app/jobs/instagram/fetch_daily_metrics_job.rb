module Instagram
  class FetchDailyMetricsJob < ApplicationJob
    queue_as :metrics

    def perform(recorded_on = Date.current)
      account = InstagramAccount.singleton
      return unless account.connected?

      client = MetaGraph::Client.new(access_token: account.access_token)
      data = client.get("/#{account.ig_user_id}", query: { fields: "followers_count,media_count" })

      DailyMetric.find_or_initialize_by(recorded_on: recorded_on).tap do |metric|
        metric.followers_count = data["followers_count"]
        metric.media_count = data["media_count"]
        metric.payload = data
        metric.save!
      end
    rescue MetaGraph::Error => e
      Rails.logger.error("Failed to fetch metrics: #{e.message}")
      raise
    end
  end
end
