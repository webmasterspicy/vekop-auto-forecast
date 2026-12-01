require "rails_helper"

RSpec.describe SubscriptionMaintenanceJob do
  it "runs the daily subscription maintenance" do
    user = create(:user, :with_profile, tier: "full")
    ended = create(:subscription, :active, user: user, paid_on: Date.current.advance(months: -1) - 1)

    result = described_class.perform_now

    expect(result.expired).to eq(1)
    expect(ended.reload).to be_expired
    expect(user.reload).to be_demo
  end

  it "is scheduled daily by sidekiq-cron from config/schedule.yml" do
    schedule = YAML.load_file(Rails.root.join("config/schedule.yml"))
    entry = schedule.fetch("subscription_maintenance")

    expect(entry["class"].constantize).to eq(described_class)
    cron = Fugit.parse_cron(entry["cron"])
    expect(cron).to be_present
    expect(cron.timezone.name).to eq("Europe/Budapest")
    expect([cron.hours, cron.minutes]).to eq([[6], [15]])
  end
end
