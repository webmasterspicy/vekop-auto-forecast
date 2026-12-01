# Automatic e-mails to users (registration and confirmation e-mails are sent
# by Devise; subscription e-mails by SubscriptionMailer).
class UserMailer < ApplicationMailer
  def welcome(user)
    @user = user
    mail to: user.email, subject: "Welcome to Auto-Forecast"
  end

  def tier_changed(user)
    @user = user
    subject = user.full? ? "Your full version is active" : "Your account has been changed to the demo version"
    mail to: user.email, subject: subject
  end

  # "Password sending": an administrator has created the account; the link
  # lets the user set a password (a Devise reset-password token).
  def account_created(user, token)
    @user = user
    @token = token
    @valid_for = Devise.reset_password_within.inspect
    mail to: user.email, subject: "Your Auto-Forecast account has been created"
  end
end
