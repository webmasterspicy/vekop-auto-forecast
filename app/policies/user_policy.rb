# User directory administration: only admins can list, create and change
# users. Admins cannot disable or demote themselves.
class UserPolicy < ApplicationPolicy
  def index? = user.admin?
  def show? = user.admin?
  def create? = user.admin?
  def update? = user.admin?
  def toggle_disabled? = user.admin? && record != user
  def change_role? = user.admin? && record != user
  def unlock? = user.admin?
  def newsletter_export? = user.admin?
end
