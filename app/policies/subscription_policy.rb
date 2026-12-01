class SubscriptionPolicy < ApplicationPolicy
  def index? = user.admin?
  def show? = owner? || user.admin?
  def cancel? = owner? && record.pending_payment?

  def record_payment? = user.admin? && record.pending_payment?
  def admin_cancel? = user.admin? && (record.pending_payment? || record.active?)

  private

  def owner? = record.user_id == user.id
end
