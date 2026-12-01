module Admin
  class DashboardController < BaseController
    def show
      @users_by_tier = User.group(:tier).count
      @users_total = User.count
      @disabled_count = User.where(disabled: true).count
      @unconfirmed_count = User.where(confirmed_at: nil).count
      @pending_orders = Subscription.pending_payment.includes(:user).order(:created_at)
      @plans_active = Scenario.active.count
      @plans_archived = Scenario.archived.count
      @runs_30_days = ForecastRun.where(created_at: 30.days.ago..).group(:status).count
      @recent_users = User.order(created_at: :desc).limit(8)
    end
  end
end
