module Meta
  class PermissionUsageNotes
    NOTES = {
      "instagram_basic" => "Read the connected Instagram Professional account identity.",
      "instagram_manage_messages" => "Receive and send Instagram DMs for users who message the connected account.",
      "instagram_manage_comments" => "Receive and reply to comments on media owned by the connected Instagram Professional account.",
      "pages_show_list" => "Find Facebook Pages available to the authenticating user.",
      "pages_read_engagement" => "Read Page and Instagram linkage metadata needed to resolve the connected account."
    }.freeze

    def self.all
      NOTES
    end
  end
end
