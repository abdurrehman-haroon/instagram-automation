namespace :metrics do
  desc "Fetch today's Instagram metrics"
  task fetch: :environment do
    Instagram::FetchDailyMetricsJob.perform_later(Date.current)
    puts "FetchDailyMetricsJob enqueued for #{Date.current}"
  end
end
