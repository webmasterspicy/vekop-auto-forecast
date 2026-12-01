# Permissions on plans, including the demo/full tier limits:
#   demo: one product series per plan, fully automatic forecasting
#   full: product hierarchy, seasonal settings, manual correction, graphical planner, API
# Archived plans are read-only for everybody.
class ScenarioPolicy < ApplicationPolicy
  def index? = true
  def create? = true
  def show? = owner?
  def copy? = owner?
  def export? = owner?
  def destroy? = owner?

  def update? = owner? && record.active?
  def archive? = update?
  def upload? = update?
  def run_forecast? = update?

  # Adding a product by hand; the demo tier keeps its one-series limit.
  def create_product?
    update? && (user.full? || record.products.count < AppSetting.get(:demo_max_products))
  end

  def manage_hierarchy? = update? && user.full?
  def adjust_seasonality? = update? && user.full?
  def correct_plan? = update? && user.full?

  class Scope < Scope
    def resolve = scope.where(user: user)
  end

  private

  def owner? = record.user_id == user.id
end
