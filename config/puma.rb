# Puma serves the app locally (Docker Compose) and on Heroku web dynos.
threads_count = ENV.fetch("RAILS_MAX_THREADS", 3)
threads threads_count, threads_count

port ENV.fetch("PORT", 3000)

# Heroku: run several processes per dyno when WEB_CONCURRENCY is set.
workers ENV.fetch("WEB_CONCURRENCY", 0).to_i
preload_app! if ENV.fetch("WEB_CONCURRENCY", 0).to_i > 0

plugin :tmp_restart
pidfile ENV["PIDFILE"] if ENV["PIDFILE"]
