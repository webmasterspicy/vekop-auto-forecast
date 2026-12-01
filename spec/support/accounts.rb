# Accounts and subscriptions specs: time travel for subscription dates, and
# empty rate-limit counters (sign-in, API) at the start of every example. In
# the test environment the counters live in a process-wide memory store
# (config/initializers/rate_limits.rb), and every request spec comes from
# the same IP address.
RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

RSpec.configure do |config|
  config.include ActiveSupport::Testing::TimeHelpers

  config.before { RateLimits.store.clear }
end
