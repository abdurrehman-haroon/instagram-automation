module Consumer
  # The business edits its own buttons: the admin actions, with its own views and layout.
  class QuickRepliesController < Admin::Config::QuickRepliesController
    skip_before_action :require_admin
    layout "consumer"
  end
end
