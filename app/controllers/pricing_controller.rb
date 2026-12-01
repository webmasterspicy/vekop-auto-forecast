# Public pricing page: the free demo and the full version with its monthly,
# quarterly and annual subscription options (13 C, freemium).
class PricingController < ApplicationController
  skip_before_action :authenticate_user!

  def show
    @periods = BillingPeriod.all
    @current = current_user&.current_subscription
    @pending = current_user&.pending_subscription
  end
end
