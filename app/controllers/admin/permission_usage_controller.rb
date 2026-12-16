module Admin
  class PermissionUsageController < BaseController
    def index
      @permission_usage_notes = Meta::PermissionUsageNotes::NOTES
    end
  end
end
