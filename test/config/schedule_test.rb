require "test_helper"

class ScheduleTest < ActiveSupport::TestCase
  test "every scheduled job is valid and points at a real job class" do
    schedule = YAML.load_file(Rails.root.join("config/schedule.yml"))
    assert_includes schedule.values.pluck("class"), "Instagram::ResetExpiredHandoffsJob"

    schedule.each do |name, options|
      job = Sidekiq::Cron::Job.new(options.merge("name" => name))
      assert job.valid?, job.errors.to_sentence
      assert_operator options["class"].constantize, :<, ApplicationJob
    end
  end
end
