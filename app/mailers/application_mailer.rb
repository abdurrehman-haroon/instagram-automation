class ApplicationMailer < ActionMailer::Base
  DEFAULT_FROM_EMAIL = "noreply@dmdealer.xyz"

  default from: -> { mail_from_address }
  layout "mailer"

  private

  def mail_from_address
    email = ENV.fetch("MAIL_FROM", DEFAULT_FROM_EMAIL).presence || DEFAULT_FROM_EMAIL
    name = ENV["MAIL_FROM_NAME"].presence

    name ? email_address_with_name(email, name) : email
  end
end
