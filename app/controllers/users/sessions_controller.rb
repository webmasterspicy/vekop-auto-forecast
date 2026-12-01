module Users
  # Devise sign-in with a rate limit per IP address: at most 10 sign-in
  # attempts in 3 minutes, on top of the account lock after 10 failed
  # attempts (Devise :lockable).
  class SessionsController < Devise::SessionsController
    SIGN_IN_LIMIT = 10
    SIGN_IN_PERIOD = 3.minutes

    rate_limit to: SIGN_IN_LIMIT, within: SIGN_IN_PERIOD, only: :create, name: "sign-in",
               store: RateLimits.store, with: :too_many_sign_in_attempts

    private

    def too_many_sign_in_attempts
      self.resource = resource_class.new(email: params.dig(resource_name, :email).to_s.strip)
      flash.now[:alert] = "Too many sign-in attempts. Please wait a few minutes and try again."
      render :new, status: :too_many_requests
    end
  end
end
