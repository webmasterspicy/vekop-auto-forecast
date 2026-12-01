# Common landing page after sign-in: the module shell with links to the
# Forecasting and Reporting modules and the user's recent plans.
class DashboardController < ApplicationController
  def show
    @active_scenarios = current_user.scenarios.active.recent.limit(5)
    @archived_count = current_user.scenarios.archived.count
    @recent_runs = ForecastRun.joins(:scenario).where(scenarios: { user_id: current_user.id })
                              .includes(:scenario).order(created_at: :desc).limit(5)
    @products_count = Product.joins(:scenario).where(scenarios: { user_id: current_user.id, status: "active" }).count
  end
end
