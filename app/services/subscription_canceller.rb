# Cancels a subscription. Users can cancel their own orders while they wait
# for payment; administrators can also cancel a paid subscription, after
# which the user goes back to the demo tier unless another paid subscription
# covers today. When an administrator cancels, the user is e-mailed.
class SubscriptionCanceller
  class Error < StandardError; end

  def initialize(subscription, by:, today: Date.current)
    @subscription = subscription
    @by = by
    @today = today
  end

  def call
    check!
    user = @subscription.user
    downgraded = false
    Subscription.transaction do
      @subscription.cancel!(by: @by)
      if user.full? && !user.subscriptions.covering(@today).exists? && @subscription.paid?
        user.update!(tier: "demo")
        downgraded = true
      end
    end
    SubscriptionMailer.cancelled(@subscription, downgraded).deliver_later if by_admin?
    @subscription
  end

  private

  def by_admin? = @by.admin? && @by != @subscription.user

  def check!
    if @subscription.pending_payment?
      return if by_admin? || @by == @subscription.user
    elsif @subscription.active?
      return if by_admin?
    end

    raise Error, "This subscription cannot be cancelled."
  end
end
