# Daily subscription run: renewal reminders and expiry (SubscriptionMaintenance).
# Scheduled by sidekiq-cron from config/schedule.yml; on Heroku Scheduler the
# same work runs as `bin/rails subscriptions:maintain`.
class SubscriptionMaintenanceJob < ApplicationJob
  queue_as :default

  def perform
    result = SubscriptionMaintenance.new.call
    Rails.logger.info("[subscriptions] #{result}")
    result
  end
end
