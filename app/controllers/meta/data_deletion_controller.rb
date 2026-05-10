module Meta
  class DataDeletionController < ActionController::Base
    skip_forgery_protection

    def create
      if params[:signed_request].blank?
        render json: { error: "signed_request is required" }, status: :bad_request
        return
      end

      render json: {
        url: data_deletion_url,
        confirmation_code: "meta-data-deletion-#{SecureRandom.hex(8)}"
      }
    end
  end
end
