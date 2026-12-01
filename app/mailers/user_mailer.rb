class UserMailer < ApplicationMailer
  def welcome(user)
    @user = user
    mail to: user.email, subject: "Welcome to Auto-Forecast"
  end

  def tier_changed(user)
    @user = user
    if user.full?
      subject = "Your full version is active"
    else
      subject = "Your account has been changed to the demo version"
    end
    mail to: user.email, subject: subject
  end

  def account_created(user, token)
    @user = user
    @token = token
    @valid_for = Devise.reset_password_within.inspect
    mail to: user.email, subject: "Your Auto-Forecast account has been created"
  end
end
