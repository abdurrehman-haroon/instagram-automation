module Workflow
  module DirectStatusUpdateGuard
    THREAD_KEY = :workflow_direct_status_update_allowed

    module_function

    def allow
      previous = Thread.current[THREAD_KEY]
      Thread.current[THREAD_KEY] = true
      yield
    ensure
      Thread.current[THREAD_KEY] = previous
    end

    def allowed?
      Thread.current[THREAD_KEY] == true
    end
  end
end
