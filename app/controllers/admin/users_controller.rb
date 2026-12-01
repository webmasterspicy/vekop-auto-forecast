module Admin
  # User directory: list, edit and disable users, change tier and role.
  # Setting the tier to "full" stands in for the paid subscription.
  class UsersController < BaseController
    before_action :load_user, except: :index

    def index
      authorize User
      @users = User.search(params[:q]).order(created_at: :desc)
      @users = @users.where(tier: params[:tier]) if User::TIERS.include?(params[:tier])
      @users = @users.where(role: params[:role]) if User::ROLES.include?(params[:role])
      @users = @users.where(disabled: true) if params[:status] == "disabled"
      @users = @users.pending_upgrade if params[:status] == "upgrade"
      @users = @users.page(params[:page]).per(25)
    end

    def show
      authorize @user
      @scenarios = @user.scenarios.order(updated_at: :desc)
    end

    def edit
      authorize @user
    end

    def update
      authorize @user
      attrs = user_params
      attrs = attrs.except(:role, :disabled) unless policy(@user).change_role?
      previous_tier = @user.tier

      if @user.update(attrs)
        UserMailer.tier_changed(@user).deliver_later if @user.tier != previous_tier
        redirect_to admin_user_path(@user), notice: "User #{@user.email} has been updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def toggle_disabled
      authorize @user
      @user.update!(disabled: !@user.disabled?)
      redirect_back fallback_location: admin_users_path,
                    notice: "#{@user.email} has been #{@user.disabled? ? 'disabled' : 'enabled'}."
    end

    private

    def load_user
      @user = User.find(params[:id])
    end

    def user_params
      params.expect(user: [:name, :email, :company, :tier, :role, :disabled, :job_title, :phone,
                           :company_address, :company_tax_number, :industry, :company_size, :erp_system])
    end
  end
end
