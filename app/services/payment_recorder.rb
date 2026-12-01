# Records the payment of an order and activates the subscription: an
# administrator does this when the bank transfer arrives (Admin →
# Subscriptions → Record payment). A payment gateway would call it from its
# payment confirmation instead.
#
# The period starts on the payment date, or the day after the user's current
# paid period ends (renewal). The user's tier becomes full and the user is
# e-mailed.
class PaymentRecorder
  class Error < StandardError; end

  def initialize(subscription, paid_on:, note: nil, recorded_by: nil, today: Date.current)
    @subscription = subscription
    @paid_on = paid_on
    @note = note
    @recorded_by = recorded_by
    @today = today
  end

  def call
    check!
    Subscription.transaction do
      @subscription.activate!(paid_on: @paid_on, note: @note, recorded_by: @recorded_by)
      @subscription.user.update!(tier: "full") unless @subscription.user.full?
    end
    SubscriptionMailer.payment_received(@subscription).deliver_later
    @subscription
  end

  private

  def check!
    raise Error, "Only an order waiting for payment can be paid." unless @subscription.pending_payment?
    raise Error, "Please enter the payment date." if @paid_on.blank?
    raise Error, "The payment date cannot be in the future." if @paid_on > @today
    return unless @paid_on < @subscription.created_at.to_date

    raise Error, "The payment date cannot be before the order date (#{@subscription.created_at.to_date})."
  end
end
