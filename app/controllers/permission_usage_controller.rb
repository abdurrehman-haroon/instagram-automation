class PermissionUsageController < ApplicationController
  def index
    @permission_usage_notes = Meta::PermissionUsageNotes::NOTES
  end
end
