# Counter store for the Rails rate limits on sign-in (Users::SessionsController)
# and on the API (Api::V1::BaseController). The counters live in the
# application cache (Redis in production when REDIS_URL is set). The test
# environment's cache is a null store that keeps nothing, so there the limits
# get a private in-memory store (cleared before every example).
module RateLimits
  def self.store
    @store ||= if Rails.cache.is_a?(ActiveSupport::Cache::NullStore)
                 ActiveSupport::Cache::MemoryStore.new
               else
                 Rails.cache
               end
  end
end
