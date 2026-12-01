class SubscriptionMaintenanceJob < ApplicationJob
  queue_as :default

  def perform
    result = SubscriptionMaintenance.new.call
    Rails.logger.info("[subscriptions] #{result}")
    result
  end
end
