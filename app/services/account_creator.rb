class AccountCreator
  def initialize(attributes)
    @attributes = attributes
  end

  def call
    # random password nobody ever sees; the user sets their own from the reset link
    password = Devise.friendly_token(32)
    user = User.new(@attributes.merge(password: password, password_confirmation: password))
    user.skip_confirmation!
    return user unless user.save

    raw_token, hashed_token = Devise.token_generator.generate(User, :reset_password_token)
    user.update_columns(reset_password_token: hashed_token, reset_password_sent_at: Time.now.utc)
    UserMailer.account_created(user, raw_token).deliver_later
    user
  end
end
