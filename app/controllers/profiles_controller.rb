# The user's own profile: contact details, the detailed company profile
# needed for the full version, the subscription and its history, the
# newsletter opt-in and the API token.
class ProfilesController < ApplicationController
  def show
    @user = current_user
    @subscriptions = @user.subscriptions.newest_first
    @current = @user.current_subscription
    @pending = @user.pending_subscription
  end

  def edit
    @user = current_user
  end

  def update
    @user = current_user
    if @user.update(profile_params)
      # Coming from the subscribe flow: continue with the order.
      if (period = params[:subscribe].presence_in(BillingPeriod::KEYS)) && @user.profile_complete?
        redirect_to new_subscription_path(period: period), notice: "Your profile has been saved."
      else
        redirect_to profile_path, notice: "Your profile has been saved."
      end
    else
      render :edit, status: :unprocessable_content
    end
  end

  def generate_api_token
    unless current_user.full?
      return redirect_to profile_path, alert: "API access is part of the full version."
    end

    current_user.generate_api_token!
    redirect_to profile_path(anchor: "api"), notice: "A new API token has been generated. The previous token no longer works."
  end

  def revoke_api_token
    current_user.revoke_api_token!
    redirect_to profile_path(anchor: "api"), notice: "Your API token has been revoked."
  end

  private

  def profile_params
    params.expect(user: [:name, :company, :job_title, :phone, :company_address, :company_tax_number,
                         :industry, :company_size, :erp_system, :newsletter])
  end
end
