class AdminMailer < ApplicationMailer
  helper SubscriptionsHelper

  # A user has ordered the full version; the payment is to be recorded when
  # the bank transfer arrives.
  def subscription_ordered(admin, subscription)
    @admin = admin
    @subscription = subscription
    @user = subscription.user
    mail to: admin.email,
         subject: "New order #{subscription.reference}: #{@user.display_name} (#{@user.company}), " \
                  "#{subscription.period_label.downcase}, #{SubscriptionsHelper.money(subscription.amount, subscription.currency)}"
  end
end
