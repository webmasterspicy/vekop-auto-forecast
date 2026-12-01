# The daily subscription run (SubscriptionMaintenanceJob through sidekiq-cron,
# or `bin/rails subscriptions:maintain` from Heroku Scheduler):
#
# 1. Renewal reminder: e-mails the user 7 days before a paid subscription
#    ends (once per subscription; not when a later paid period continues it).
# 2. Expiry: a paid subscription whose last day has passed becomes expired,
#    and its user goes back to the demo tier unless another paid subscription
#    covers today. The user is e-mailed.
#
# Only users whose subscription expires are touched: an account set to full
# by an administrator without a subscription stays full.
class SubscriptionMaintenance
  REMINDER_DAYS = 7

  Result = Struct.new(:reminded, :expired, :downgraded, keyword_init: true) do
    def to_s = "#{reminded} reminder(s) sent, #{expired} subscription(s) expired, #{downgraded} user(s) back to demo"
  end

  def initialize(today: Date.current)
    @today = today
  end

  def call
    reminded = send_reminders
    expired, downgraded = expire_subscriptions
    Result.new(reminded: reminded, expired: expired, downgraded: downgraded)
  end

  private

  def send_reminders
    due = Subscription.active.where(reminder_sent_at: nil, ends_on: @today..(@today + REMINDER_DAYS))
    due.includes(:user).find_each.count do |subscription|
      next false if continued?(subscription)

      subscription.update!(reminder_sent_at: Time.current)
      SubscriptionMailer.renewal_reminder(subscription).deliver_later
      true
    end
  end

  def expire_subscriptions
    expired = downgraded = 0
    Subscription.active.where(ends_on: ...@today).includes(:user).find_each do |subscription|
      user = subscription.user
      demoted = Subscription.transaction do
        subscription.expire!
        next false unless user.full? && !user.subscriptions.covering(@today).exists?

        user.update!(tier: "demo")
      end
      expired += 1
      next unless demoted

      downgraded += 1
      SubscriptionMailer.expired(subscription).deliver_later
    end
    [expired, downgraded]
  end

  # A later paid period follows this one (the user has renewed).
  def continued?(subscription)
    subscription.user.subscriptions.active.where("ends_on > ?", subscription.ends_on).exists?
  end
end
