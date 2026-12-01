module Admin
  class BaseController < ApplicationController
    before_action :require_admin!

    private

    def require_admin!
      redirect_to root_path, alert: "The admin area is only available to administrators." unless current_user.admin?
    end
  end
end
