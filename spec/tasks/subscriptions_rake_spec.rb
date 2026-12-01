require "rails_helper"
require "rake"

RSpec.describe "rake subscriptions:maintain" do
  before(:all) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("subscriptions:maintain")
  end

  let(:task) { Rake::Task["subscriptions:maintain"] }

  after { task.reenable }

  it "sends reminders and expires ended subscriptions, like the scheduled job (for Heroku Scheduler)" do
    reminded = create(:subscription, :active, starts_on: Date.current - 20, paid_on: Date.current - 20,
                                              ends_on: Date.current + 7)
    expired = create(:subscription, :active, paid_on: Date.current.advance(months: -1) - 1)
    expired.user.update!(tier: "full")

    expect { task.invoke }
      .to output("Subscriptions: 1 reminder(s) sent, 1 subscription(s) expired, 1 user(s) back to demo.\n").to_stdout
      .and have_enqueued_mail(SubscriptionMailer, :renewal_reminder).with(reminded)

    expect(expired.reload).to be_expired
    expect(expired.user.reload).to be_demo
  end
end
