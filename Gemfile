source "https://rubygems.org"

gem "rails", "~> 8.1.4"
gem "pg", "~> 1.5"
gem "puma", ">= 6.0"
gem "bootsnap", require: false
gem "tzinfo-data", platforms: %i[windows jruby]

# Classic asset pipeline. Node.js is the ExecJS runtime Terser uses to
# compress JavaScript for production.
gem "sprockets-rails"
gem "jquery-rails"
gem "terser"

# Authentication, user/role directory and permissions
gem "devise"
gem "pundit"

# Background jobs (forecast runs, e-mails) on Redis
gem "sidekiq"
# Daily scheduled jobs (subscription reminders and expiry), MIT licence
gem "sidekiq-cron"
# Redis client for the Rails cache store in production (see production.rb)
gem "redis"

# Data import/export
gem "csv"
gem "caxlsx"

# Pagination in admin lists
gem "kaminari"

group :development, :test do
  gem "debug", platforms: %i[mri windows], require: "debug/prelude"
  gem "bundler-audit", require: false
  gem "rspec-rails"
  gem "factory_bot_rails"
end

group :development do
  gem "web-console"
  # All e-mails sent in development can be read at /letter_opener
  gem "letter_opener_web"
end
