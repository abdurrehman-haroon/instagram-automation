class PermissionUsageController < ApplicationController
  def index
    @permission_usage_notes = Meta::PermissionUsageNotes.all
  end
end
