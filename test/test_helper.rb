ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

# Rails 8.0.4 line filtering expects older minitest run arity.
# This keeps `bin/rails test file1 file2 ...` working with minitest 6.
module Rails
  module LineFiltering
    def run(*args, **kwargs, &block)
      if args[1].is_a?(Hash)
        options = args[1]
        args[1] = options.merge(filter: Rails::TestUnit::Runner.compose_filter(self, options[:filter]))
      else
        kwargs = kwargs.merge(filter: Rails::TestUnit::Runner.compose_filter(self, kwargs[:filter]))
      end

      super(*args, **kwargs, &block)
    end
  end
end

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end
