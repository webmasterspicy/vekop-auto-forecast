# Staging is identical to production (same code, same add-ons, its own Heroku
# app and database) so that every release is checked before it is promoted
# through the Heroku pipeline. Only logging is more verbose.
require_relative "production"

Rails.application.configure do
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "debug")
end
