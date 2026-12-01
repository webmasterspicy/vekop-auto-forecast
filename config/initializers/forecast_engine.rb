# The forecast engine (lib/forecast_engine) is plain Ruby with no Rails
# dependency. It is excluded from autoloading in config/application.rb and
# loaded once here.
require Rails.root.join("lib/forecast_engine").to_s
