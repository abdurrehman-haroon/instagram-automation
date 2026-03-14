ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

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
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end
