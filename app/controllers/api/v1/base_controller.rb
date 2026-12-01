module Api
  module V1
    # JSON REST API for ERP integration. Authentication is a per-user token
    # (generated on the profile page) sent as
    #   Authorization: Token token=<token>
    # Only full-tier users can use the API.
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      before_action :authenticate!

      rescue_from ActiveRecord::RecordNotFound do
        render_error :not_found, "Not found"
      end
      rescue_from ActionController::ParameterMissing do |e|
        render_error :unprocessable_content, e.message
      end

      private

      attr_reader :current_user

      def authenticate!
        @current_user = authenticate_with_http_token do |token, _options|
          token.present? ? User.find_by(api_token: token) : nil
        end
        return render_error(:unauthorized, "Missing or invalid API token") unless @current_user
        return render_error(:forbidden, "This account is disabled") if @current_user.disabled?

        render_error(:forbidden, "API access is part of the full version") unless @current_user.full?
      end

      def find_plan(param = :plan_id)
        current_user.scenarios.find(params.require(param))
      end

      def render_error(status, message, details = {})
        render json: { error: message }.merge(details), status: status
      end

      def period(date) = date&.strftime("%Y-%m")
    end
  end
end
