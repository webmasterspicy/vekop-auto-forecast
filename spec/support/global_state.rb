# State that lives outside the test transaction and has to be reset between
# examples: the AppSetting value cache (a class-level instance variable) and
# the e-mails delivered by perform_enqueued_jobs.
RSpec.configure do |config|
  config.before do
    AppSetting.reset_cache
    ActionMailer::Base.deliveries.clear
  end

  config.after do
    AppSetting.reset_cache
  end
end
