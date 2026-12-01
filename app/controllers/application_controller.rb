class ApplicationController < ActionController::Base
  include Pundit::Authorization

  before_action :authenticate_user!
  before_action :configure_permitted_parameters, if: :devise_controller?

  rescue_from Pundit::NotAuthorizedError, with: :not_authorized
  rescue_from ActiveRecord::RecordNotFound, with: :not_found

  private

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: %i[name company])
    devise_parameter_sanitizer.permit(:account_update, keys: %i[name])
  end

  def not_authorized(exception)
    message =
      case exception.query.to_s
      when "manage_hierarchy?", "adjust_seasonality?", "correct_plan?"
        if current_user&.demo? && exception.record.is_a?(Scenario) && exception.record.active?
          "This feature is part of the full version. Complete your profile and request an upgrade."
        else
          "Archived plans are read-only. Copy the plan to continue working on it."
        end
      when "update?", "upload?", "run_forecast?", "archive?"
        "Archived plans are read-only. Copy the plan to continue working on it."
      else
        "You are not allowed to do that."
      end

    respond_to do |format|
      format.json { render json: { error: message }, status: :forbidden }
      format.any { redirect_back fallback_location: root_path, alert: message }
    end
  end

  def not_found
    respond_to do |format|
      format.json { render json: { error: "Not found" }, status: :not_found }
      format.any { redirect_to root_path, alert: "The page you were looking for does not exist." }
    end
  end

  # Plans are always looked up through the signed-in user's own plans.
  def load_scenario(param = :scenario_id)
    @scenario = current_user.scenarios.find(params[param])
  end
end
