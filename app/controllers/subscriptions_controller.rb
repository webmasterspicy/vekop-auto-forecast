# Ordering the full version: choose a period → confirm → the order waits for
# payment and the pro-forma invoice is e-mailed (SubscriptionOrder). The
# full version needs a complete company profile, because the pro-forma
# invoice is issued to the company.
class SubscriptionsController < ApplicationController
  before_action :require_complete_profile, only: %i[new create]
  before_action :load_subscription, only: %i[show cancel]

  # Without a valid ?period= this is the period choice; with one it is the
  # confirmation page.
  def new
    if (pending = current_user.pending_subscription)
      return redirect_to subscription_path(pending),
                         alert: "You already have an order waiting for payment. Cancel it first if you want to " \
                                "choose another period."
    end

    @periods = BillingPeriod.all
    @current = current_user.current_subscription
    @subscribed_until = current_user.subscribed_until
    @period = BillingPeriod.find(params[:period])
    render :confirm if @period
  end

  def create
    subscription = SubscriptionOrder.new(current_user, params[:period]).call
    redirect_to subscription_path(subscription),
                notice: "Thank you for your order. We have e-mailed you the pro-forma invoice; " \
                        "the full version is activated when your payment arrives."
  rescue SubscriptionOrder::Error => e
    redirect_to new_subscription_path, alert: e.message
  end

  # The order and its pro-forma invoice (printable).
  def show
    authorize @subscription
  end

  def cancel
    authorize @subscription
    SubscriptionCanceller.new(@subscription, by: current_user).call
    redirect_to profile_path(anchor: "upgrade"), notice: "Your order #{@subscription.reference} has been cancelled."
  end

  private

  def load_subscription
    @subscription = current_user.subscriptions.find(params[:id])
  end

  def require_complete_profile
    return if current_user.profile_complete?

    period = params[:period].presence_in(BillingPeriod::KEYS) || "monthly"
    redirect_to edit_profile_path(subscribe: period),
                alert: "Please complete your company profile first: the pro-forma invoice is issued to your company."
  end
end
