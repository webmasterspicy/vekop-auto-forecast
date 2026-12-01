class PricingController < ApplicationController
  skip_before_action :authenticate_user!

  def show
    @periods = BillingPeriod.all
    @current = current_user&.current_subscription
    @pending = current_user&.pending_subscription
  end
end
