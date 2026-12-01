class SubscriptionOrder
  class Error < StandardError; end

  def initialize(user, period)
    @user = user
    @period = period.to_s
  end

  def call
    check!
    subscription = Subscription.order_for(@user, @period)
    subscription.save!

    SubscriptionMailer.pro_forma(subscription).deliver_later
    User.admins.find_each { |admin| AdminMailer.subscription_ordered(admin, subscription).deliver_later }
    subscription
  end

  private

  def check!
    raise Error, "Please choose a subscription period." unless BillingPeriod::KEYS.include?(@period)
    unless @user.profile_complete?
      raise Error, "Please complete your company profile first: the pro-forma invoice is issued to your company."
    end
    return unless (pending = @user.pending_subscription)

    raise Error, "You already have an order waiting for payment (#{pending.reference}). " \
                 "Cancel it first if you want to choose another period."
  end
end
