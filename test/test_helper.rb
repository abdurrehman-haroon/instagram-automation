ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

Dir[Rails.root.join("test/support/**/*.rb")].sort.each { |file| require file }

module Rails
  module Minitest6LineFilteringCompatibility
    def run(klass, method_name, reporter)
      super
    end

    def run_suite(reporter, options = {})
      options = options.merge(
        filter: Rails::TestUnit::Runner.compose_filter(self, options[:filter])
      )

      super(reporter, options)
    end
  end
end

ActiveSupport::TestCase.singleton_class.prepend(
  Rails::Minitest6LineFilteringCompatibility
)

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)
    fixtures :all

    include WorkflowTestHelper
  end
end
