class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("MAIL_FROM", '"PLAN@" <no-reply@localhost>')
  layout "mailer"
end
