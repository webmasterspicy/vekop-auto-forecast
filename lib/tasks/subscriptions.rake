namespace :subscriptions do
  desc "Daily subscription run: renewal reminders and expiry (for Heroku Scheduler; Sidekiq runs it via sidekiq-cron)"
  task maintain: :environment do
    result = SubscriptionMaintenance.new.call
    puts "Subscriptions: #{result}."
  end
end
