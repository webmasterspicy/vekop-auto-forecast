require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "sprockets/railtie"

Bundler.require(*Rails.groups)

module VekopForecast
  class Application < Rails::Application
    config.load_defaults 8.1

    # lib/forecast_engine is a plain-Ruby library with its own entry point
    # (required in config/initializers/forecast_engine.rb), so keep it out of
    # Zeitwerk autoloading.
    config.autoload_lib(ignore: %w[assets tasks forecast_engine forecast_engine.rb])

    config.time_zone = "Budapest"
    config.i18n.default_locale = :en

    # Forecast runs and e-mails go through Sidekiq on Redis.
    config.active_job.queue_adapter = :sidekiq

    config.generators do |g|
      g.test_framework :rspec
      g.helper false
      g.stylesheets false
      g.javascripts false
      g.system_tests nil
    end
  end
end
