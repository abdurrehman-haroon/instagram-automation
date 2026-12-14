module Meta
  class PermissionUsageNotes
    NOTES = {
      "instagram_basic" => "Read the connected Instagram Professional account identity.",
      "instagram_manage_messages" => "Receive and send Instagram DMs for users who message the connected account.",
      "instagram_manage_comments" => "Receive and reply to comments on media owned by the connected Instagram Professional account."
    }.freeze

    def self.all
      NOTES
    end
  end
end
