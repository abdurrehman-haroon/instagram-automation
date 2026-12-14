class LegalController < ApplicationController
  skip_before_action :require_authentication
  before_action :set_contact_email

  def privacy
  end

  def terms
  end

  def data_deletion
    @deletion_request = DataDeletionRequest.find_by(confirmation_code: params[:code].to_s) if params[:code].present?
  end

  private

  def set_contact_email
    # Never the admin's sign-in email: these pages are public.
    @contact_email = ENV["PUBLIC_CONTACT_EMAIL"].presence
  end
end
