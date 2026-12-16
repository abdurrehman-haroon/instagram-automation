module Consumer
  # The business edits its own buttons on the same pages the admins use.
  class QuickRepliesController < Admin::Config::QuickRepliesController
    skip_before_action :require_admin
  end
end
