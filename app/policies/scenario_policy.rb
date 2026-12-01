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

  # demo tier still keeps its one-series limit here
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
