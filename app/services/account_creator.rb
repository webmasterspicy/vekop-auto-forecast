# "Password sending" (8.2 C): an administrator creates an account. The
# account is created confirmed, with a random password nobody knows, and the
# user receives an e-mail with a link to set their own password. The link is
# a Devise reset-password token, valid for Devise.reset_password_within;
# afterwards "Forgot your password?" sends a new one.
class AccountCreator
  def initialize(attributes)
    @attributes = attributes
  end

  # Returns the user: persisted, or with validation errors.
  def call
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
