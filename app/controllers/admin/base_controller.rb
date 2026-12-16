module Admin
  # Pages for the people running the app. A business's own login can't open them.
  class BaseController < ApplicationController
    before_action :require_admin

    private

    def require_admin
      redirect_to root_path, alert: "That page is for admins." unless current_user&.admin?
    end
  end
end
