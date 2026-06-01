class ApplicationMailer < ActionMailer::Base
  default from: -> { InstagramAccount.first&.email.presence || ENV.fetch("SMTP_USERNAME", "from@example.com") }
  layout "mailer"
end
