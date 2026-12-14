class DataDeletionMailer < ApplicationMailer
  def request_received
    @deletion_request = params.fetch(:deletion_request)
    mail(to: params.fetch(:recipient), subject: "Meta data deletion request #{@deletion_request.confirmation_code}")
  end
end
