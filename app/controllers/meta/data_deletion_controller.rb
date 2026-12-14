module Meta
  class DataDeletionController < ActionController::Base
    skip_forgery_protection

    def create
      if params[:signed_request].blank?
        render json: { error: "signed_request is required" }, status: :bad_request
        return
      end

      meta_user_id = Meta::SignedRequest.parse(params[:signed_request])&.dig("user_id").to_s
      if meta_user_id.blank?
        Rails.logger.warn("meta_data_deletion.rejected reason=invalid_signed_request")
        render json: { error: "signed_request is invalid" }, status: :bad_request
        return
      end

      deletion_request = DataDeletionRequest.receive!(meta_user_id: meta_user_id)
      notify_admin(deletion_request)

      render json: {
        url: data_deletion_url(code: deletion_request.confirmation_code),
        confirmation_code: deletion_request.confirmation_code
      }
    end

    private

    def notify_admin(deletion_request)
      recipient = InstagramAccount.singleton.handoff_email
      return if recipient.blank?

      DataDeletionMailer.with(deletion_request: deletion_request, recipient: recipient).request_received.deliver_later
    rescue StandardError => e
      # The request is already saved, so Meta should still get its confirmation.
      Rails.logger.error("meta_data_deletion.notify_failed request_id=#{deletion_request.id} error=#{e.class}: #{e.message}")
    end
  end
end
