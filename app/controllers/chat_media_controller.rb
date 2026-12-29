# A photo or voice note from a chat. These can be private, such as a payment receipt, so they are only served to
# someone who is signed in; Active Storage's own links would work for anybody who has one.
class ChatMediaController < ApplicationController
  include ActiveStorage::Streaming

  def show
    attachment = ActiveStorage::Attachment.find_by!(id: params[:id], record_type: "InstagramMessage")

    expires_in 1.day
    # Safari plays a voice note only when it can ask for it in parts.
    if request.headers["Range"].present?
      send_blob_byte_range_data(attachment.blob, request.headers["Range"])
    else
      response.headers["Accept-Ranges"] = "bytes"
      # A file, such as a PDF from a stranger, is downloaded, never opened as part of our site.
      disposition = attachment.content_type.start_with?("image/", "audio/", "video/") ? "inline" : "attachment"
      send_data attachment.download, type: attachment.content_type, disposition: disposition, filename: attachment.filename.to_s
    end
  end
end
