require "csv"

module Admin
  # User directory: list, create, edit, disable and unlock users, change tier
  # and role, export the newsletter list. The tier normally follows the
  # user's paid subscription (Admin → Subscriptions); setting it here by hand
  # is a manual override that the subscription run leaves alone.
  class UsersController < BaseController
    before_action :load_user, except: %i[index new create newsletter_export]

    def index
      authorize User
      @users = User.search(params[:q]).order(created_at: :desc)
      @users = @users.where(tier: params[:tier]) if User::TIERS.include?(params[:tier])
      @users = @users.where(role: params[:role]) if User::ROLES.include?(params[:role])
      case params[:status]
      when "disabled" then @users = @users.where(disabled: true)
      when "locked" then @users = @users.access_locked
      when "payment" then @users = @users.with_pending_order
      end
      case params[:newsletter]
      when "yes" then @users = @users.where(newsletter: true)
      when "no" then @users = @users.where(newsletter: false)
      end
      @users = @users.page(params[:page]).per(25)
      @pending_user_ids = Subscription.pending_payment.where(user_id: @users.map(&:id)).distinct.pluck(:user_id)
    end

    def show
      authorize @user
      @scenarios = @user.scenarios.order(updated_at: :desc)
      @subscriptions = @user.subscriptions.newest_first
    end

    # "Password sending": the account is created confirmed, and the user is
    # e-mailed a link to set the password (AccountCreator).
    def new
      @user = User.new(tier: "demo", role: "user")
      authorize @user
    end

    def create
      @user = User.new
      authorize @user
      @user = AccountCreator.new(new_user_params).call
      if @user.persisted?
        redirect_to admin_user_path(@user),
                    notice: "#{@user.email} has been created and has been e-mailed a link to set the password."
      else
        render :new, status: :unprocessable_content
      end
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

    # Unlocks an account locked after too many failed sign-ins.
    def unlock
      authorize @user
      @user.unlock_access!
      redirect_back fallback_location: admin_user_path(@user), notice: "#{@user.email} has been unlocked."
    end

    # Confirmed, enabled users who opted in to the newsletter, for the
    # newsletter tool.
    def newsletter_export
      authorize User
      csv = CSV.generate do |rows|
        rows << %w[email name company tier subscribed_at]
        User.newsletter_subscribers.order(:email).each do |user|
          rows << [user.email, user.name, user.company, user.tier, user.newsletter_subscribed_at&.iso8601]
        end
      end
      send_data csv, filename: "newsletter-#{Date.current.iso8601}.csv", type: "text/csv"
    end

    private

    def load_user
      @user = User.find(params[:id])
    end

    def user_params
      params.expect(user: [:name, :email, :company, :tier, :role, :disabled, :job_title, :phone,
                           :company_address, :company_tax_number, :industry, :company_size, :erp_system])
    end

    def new_user_params
      params.expect(user: %i[name email company tier role])
    end
  end
end
