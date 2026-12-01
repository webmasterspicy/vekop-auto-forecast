# Orders and subscriptions: users see their own and can cancel an order while
# it waits for payment; administrators see all, record payments and can also
# cancel a paid subscription.
class SubscriptionPolicy < ApplicationPolicy
  def index? = user.admin?
  def show? = owner? || user.admin?
  def cancel? = owner? && record.pending_payment?

  def record_payment? = user.admin? && record.pending_payment?
  def admin_cancel? = user.admin? && (record.pending_payment? || record.active?)

  private

  def owner? = record.user_id == user.id
end
