require "rails_helper"

RSpec.describe SubscriptionMaintenance do
  let(:today) { Date.current }
  let(:user) { create(:user, :with_profile, tier: "full") }

  def run = described_class.new(today: today).call

  # A paid monthly subscription whose last day is +ends_on+.
  def paid_until(ends_on, owner: user, period: "monthly")
    months = BillingPeriod::MONTHS.fetch(period)
    starts_on = (ends_on + 1).advance(months: -months)
    create(:subscription, :active, user: owner, period: period, paid_on: starts_on, starts_on: starts_on, ends_on: ends_on)
  end

  describe "renewal reminders" do
    it "e-mails a reminder 7 days before the end, once" do
      subscription = paid_until(today + 7)

      expect { expect(run.reminded).to eq(1) }
        .to have_enqueued_mail(SubscriptionMailer, :renewal_reminder).with(subscription)
      expect(subscription.reload.reminder_sent_at).to be_present

      expect { expect(run.reminded).to eq(0) }.not_to have_enqueued_mail(SubscriptionMailer, :renewal_reminder)
    end

    it "catches up on a missed day but does not remind too early" do
      late = paid_until(today + 3)
      paid_until(today + 8, owner: create(:user, :with_profile, tier: "full"))

      expect { run }.to have_enqueued_mail(SubscriptionMailer, :renewal_reminder).with(late).once
    end

    it "does not remind when a renewal is already paid" do
      current = paid_until(today + 5)
      create(:subscription, :active, user: user, starts_on: current.ends_on + 1, paid_on: today)

      expect { expect(run.reminded).to eq(0) }.not_to have_enqueued_mail(SubscriptionMailer, :renewal_reminder)
    end
  end

  describe "expiry" do
    it "expires an ended subscription and moves the user back to demo" do
      subscription = paid_until(today - 1)

      result = nil
      expect { result = run }.to have_enqueued_mail(SubscriptionMailer, :expired).with(subscription)

      expect(result.to_h).to include(expired: 1, downgraded: 1)
      expect(subscription.reload).to be_expired
      expect(user.reload).to be_demo
    end

    it "keeps a subscription active on its last day" do
      subscription = paid_until(today)

      run

      expect(subscription.reload).to be_active
      expect(user.reload).to be_full
    end

    it "keeps the full version when a renewal covers today" do
      ended = paid_until(today - 1)
      create(:subscription, :active, user: user, starts_on: today, paid_on: today - 3)

      expect { run }.not_to have_enqueued_mail(SubscriptionMailer, :expired)

      expect(ended.reload).to be_expired
      expect(user.reload).to be_full
    end

    it "leaves a user alone whom an administrator has already set to demo" do
      paid_until(today - 1).user.update!(tier: "demo")

      expect { expect(run.downgraded).to eq(0) }.not_to have_enqueued_mail(SubscriptionMailer, :expired)
    end

    it "does not touch users set to full manually without a subscription" do
      manual = create(:user, :full)
      paid_until(today - 1)

      run

      expect(manual.reload).to be_full
    end

    it "ignores orders waiting for payment and cancelled subscriptions" do
      create(:subscription, user: user)
      create(:subscription, :cancelled, user: user, starts_on: today - 40, ends_on: today - 10)

      expect(run.to_h).to eq(reminded: 0, expired: 0, downgraded: 0)
      expect(user.reload).to be_full
    end
  end

  it "summarises the run" do
    expect(described_class::Result.new(reminded: 2, expired: 1, downgraded: 1).to_s)
      .to eq("2 reminder(s) sent, 1 subscription(s) expired, 1 user(s) back to demo")
  end
end
