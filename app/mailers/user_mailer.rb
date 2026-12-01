# Automatic e-mails to users (registration and confirmation e-mails are sent
# by Devise).
class UserMailer < ApplicationMailer
  def welcome(user)
    @user = user
    mail to: user.email, subject: "Welcome to Auto-Forecast"
  end

  def upgrade_received(user)
    @user = user
    mail to: user.email, subject: "We have received your request for the full version"
  end

  def tier_changed(user)
    @user = user
    subject = user.full? ? "Your full version is active" : "Your account has been changed to the demo version"
    mail to: user.email, subject: subject
  end
end
