module Api
  module V1
    # JSON REST API for ERP integration. Authentication is a per-user token
    # (generated on the profile page) sent as
    #   Authorization: Token token=<token>
    # Only full-tier users can use the API.
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      # At most 300 requests per minute per API token (per IP address for
      # requests without a token); then 429 Too Many Requests.
      RATE_LIMIT = 300
      RATE_LIMIT_PERIOD = 1.minute
      rate_limit to: RATE_LIMIT, within: RATE_LIMIT_PERIOD, name: "api", store: RateLimits.store,
                 by: :rate_limit_key, with: :rate_limit_exceeded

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

      # The token is hashed so it never appears in a cache key.
      def rate_limit_key
        token, _options = ActionController::HttpAuthentication::Token.token_and_options(request)
        token.present? ? "token:#{Digest::SHA256.hexdigest(token)}" : "ip:#{request.remote_ip}"
      end

      def rate_limit_exceeded
        response.set_header("Retry-After", RATE_LIMIT_PERIOD.to_i.to_s)
        render_error :too_many_requests,
                     "Rate limit exceeded: at most #{RATE_LIMIT} requests per minute per API token. " \
                     "Retry after #{RATE_LIMIT_PERIOD.to_i} seconds."
      end
    end
  end
end
