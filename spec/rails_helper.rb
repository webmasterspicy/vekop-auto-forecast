# Specs of the Rails application (models, services, requests and the ERP API).
# The forecast engine specs in spec/lib only need spec_helper.
require "spec_helper"
ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
# The compose services default to RAILS_ENV=development: never run the
# transactional specs (or enqueue jobs on Sidekiq) against another database.
abort("The specs must run with RAILS_ENV=test (current: #{Rails.env}).") unless Rails.env.test?
require "rspec/rails"

Rails.root.glob("spec/support/**/*.rb").sort.each { |file| require file }

begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

RSpec.configure do |config|
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!

  config.include FactoryBot::Syntax::Methods
  config.include Devise::Test::IntegrationHelpers, type: :request
  config.include ActiveJob::TestHelper
end
