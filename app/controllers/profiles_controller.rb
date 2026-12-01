# The user's own profile: contact details, the detailed company profile
# needed for the full tier, the upgrade request and the API token.
class ProfilesController < ApplicationController
  def show
    @user = current_user
  end

  def edit
    @user = current_user
  end

  def update
    @user = current_user
    if @user.update(profile_params)
      redirect_to profile_path, notice: "Your profile has been saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def request_upgrade
    user = current_user
    if user.full?
      redirect_to profile_path, notice: "Your account already has the full version."
    elsif !user.profile_complete?
      redirect_to edit_profile_path(upgrade: 1),
                  alert: "Please complete your company profile before requesting the full version."
    else
      user.request_upgrade!
      UserMailer.upgrade_received(user).deliver_later
      User.admins.find_each { |admin| AdminMailer.upgrade_requested(admin, user).deliver_later }
      redirect_to profile_path, notice: "Thank you. We have received your request for the full version."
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
                         :industry, :company_size, :erp_system])
  end
end
