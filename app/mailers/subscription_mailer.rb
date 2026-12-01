# E-mails about orders and subscriptions of the full version: the pro-forma
# invoice when an order is placed, payment confirmation, the renewal reminder,
# expiry and cancellation by an administrator.
class SubscriptionMailer < ApplicationMailer
  helper SubscriptionsHelper

  def pro_forma(subscription)
    setup(subscription)
    @current = @user.subscriptions.active.where(ends_on: Date.current..).where.not(id: subscription.id)
                    .order(:ends_on).last
    mail to: @user.email,
         subject: "Pro-forma invoice #{subscription.reference}: Auto-Forecast full version, " \
                  "#{subscription.period_label.downcase} subscription"
  end

  def payment_received(subscription)
    setup(subscription)
    mail to: @user.email, subject: "Payment received: your full version is active until #{I18n.l(subscription.ends_on)}"
  end

  def renewal_reminder(subscription)
    setup(subscription)
    mail to: @user.email, subject: "Your Auto-Forecast subscription ends on #{I18n.l(subscription.ends_on)}"
  end

  def expired(subscription)
    setup(subscription)
    mail to: @user.email, subject: "Your Auto-Forecast subscription has ended"
  end

  def cancelled(subscription, downgraded = false)
    setup(subscription)
    @downgraded = downgraded
    kind = subscription.paid? ? "subscription" : "order"
    mail to: @user.email, subject: "Your #{kind} #{subscription.reference} has been cancelled"
  end

  private

  def setup(subscription)
    @subscription = subscription
    @user = subscription.user
    @amount = SubscriptionsHelper.money(subscription.amount, subscription.currency)
  end
end
