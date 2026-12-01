redis_config = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }

# Heroku Redis uses self-signed certificates on its rediss:// URLs.
if redis_config[:url].start_with?("rediss://")
  redis_config[:ssl_params] = { verify_mode: OpenSSL::SSL::VERIFY_NONE }
end

Sidekiq.configure_server do |config|
  config.redis = redis_config

  # Recurring jobs (sidekiq-cron): the schedule file is loaded when the Sidekiq
  # server starts. It holds the daily subscription run (SubscriptionMaintenanceJob).
  Sidekiq::Cron.configure do |cron|
    cron.cron_schedule_file = Rails.root.join("config/schedule.yml").to_s
  end
end
Sidekiq.configure_client { |config| config.redis = redis_config }
