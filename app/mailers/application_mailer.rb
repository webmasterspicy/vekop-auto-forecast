class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("MAIL_FROM", "Auto-Forecast <no-reply@localhost>")
  layout "mailer"
end
