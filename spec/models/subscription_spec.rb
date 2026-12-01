require "rails_helper"

RSpec.describe Subscription do
  let(:user) { create(:user, :with_profile) }

  describe ".order_for" do
    it "builds an order waiting for payment at today's price with a payment due date" do
      order = described_class.order_for(user, "quarterly", today: Date.new(2026, 12, 1))
      order.save!

      expect(order).to have_attributes(period: "quarterly", months: 3, amount: 26_900, currency: "HUF",
                                       status: "pending_payment", payment_method: "bank_transfer",
                                       payment_due_on: Date.new(2026, 12, 9))
      expect(order).to be_pending_payment
      expect(order.reference).to match(/\AAF-#{Date.current.year}-\d{6}\z/o)
    end

    it "uses the payment due days and prices from the settings" do
      AppSetting.set(:payment_due_days, 15)
      AppSetting.set(:price_monthly, "12500")

      order = described_class.order_for(user, "monthly", today: Date.new(2026, 12, 1))

      expect(order.payment_due_on).to eq(Date.new(2026, 12, 16))
      expect(order.amount).to eq(12_500)
    end

    it "rejects an unknown period" do
      expect { described_class.order_for(user, "weekly") }.to raise_error(ArgumentError)
    end
  end

  describe "payment reference" do
    it "is unique" do
      first = create(:subscription)
      second = build(:subscription, reference: first.reference)

      expect(second).not_to be_valid
      expect(second.errors[:reference]).to include("has already been taken")
    end

    it "skips references that are already taken" do
      create(:subscription, reference: "AF-2026-000001")
      allow(SecureRandom).to receive(:random_number).and_return(1, 2)

      expect(described_class.generate_reference(2026)).to eq("AF-2026-000002")
    end

    it "must have the AF-<year>-<6 digits> format" do
      expect(build(:subscription, reference: "INV-1")).not_to be_valid
    end
  end

  it "validates period, months, amount and status" do
    subscription = build(:subscription, period: "weekly", months: 0, amount: -1, status: "paused")

    expect(subscription).not_to be_valid
    expect(subscription.errors.attribute_names).to include(:period, :months, :amount, :status)
  end

  it "requires the paid period once it is active" do
    subscription = build(:subscription, status: "active")

    expect(subscription).not_to be_valid
    expect(subscription.errors.attribute_names).to include(:paid_on, :starts_on, :ends_on)
  end

  describe "#activate!" do
    it "starts on the payment date and covers whole months" do
      monthly = create(:subscription, user: user)
      monthly.activate!(paid_on: Date.new(2026, 12, 1), note: "statement 12", recorded_by: user)

      expect(monthly.reload).to have_attributes(status: "active", paid_on: Date.new(2026, 12, 1),
                                                starts_on: Date.new(2026, 12, 1), ends_on: Date.new(2026, 12, 31),
                                                payment_note: "statement 12", recorded_by: user)

      annual = create(:subscription, :annual, user: create(:user, :with_profile))
      annual.activate!(paid_on: Date.new(2026, 12, 15))
      expect(annual).to have_attributes(starts_on: Date.new(2026, 12, 15), ends_on: Date.new(2027, 12, 14))
    end

    it "continues the user's current subscription when renewing" do
      create(:subscription, :annual, :active, user: user, paid_on: Date.new(2026, 1, 10))
      renewal = create(:subscription, :quarterly, user: user)

      renewal.activate!(paid_on: Date.new(2026, 12, 20))

      expect(renewal).to have_attributes(starts_on: Date.new(2027, 1, 10), ends_on: Date.new(2027, 4, 9))
    end

    it "starts on the payment date when the earlier subscription has already ended" do
      create(:subscription, :active, user: user, paid_on: Date.new(2026, 10, 1)) # until 2026-10-31
      renewal = create(:subscription, user: user)

      renewal.activate!(paid_on: Date.new(2026, 11, 5))

      expect(renewal.starts_on).to eq(Date.new(2026, 11, 5))
    end

    it "only activates an order waiting for payment" do
      subscription = create(:subscription, :cancelled)

      expect { subscription.activate!(paid_on: Date.current) }.to raise_error(ArgumentError)
    end
  end

  describe "periods and states" do
    let(:today) { Date.new(2026, 12, 1) }

    it "knows which paid subscription covers a date" do
      current = create(:subscription, :active, user: user, paid_on: Date.new(2026, 11, 15)) # until 2026-12-14
      upcoming = create(:subscription, :active, user: user, starts_on: Date.new(2026, 12, 15),
                                                paid_on: Date.new(2026, 11, 20))
      create(:subscription, user: user)

      expect(described_class.covering(today)).to contain_exactly(current)
      expect(current).to be_current(today)
      expect(upcoming).to be_upcoming(today)
      expect(upcoming).not_to be_current(today)
      expect(user.current_subscription(today)).to eq(current)
      expect(user.subscribed_until).to eq(Date.new(2027, 1, 14))
    end

    it "is overdue when the payment due date has passed" do
      expect(build(:subscription, payment_due_on: today - 1)).to be_overdue(today)
      expect(build(:subscription, payment_due_on: today)).not_to be_overdue(today)
      expect(build(:subscription, :active, payment_due_on: today - 1)).not_to be_overdue(today)
    end

    it "is cancelled and expired with a timestamp" do
      admin = create(:user, :admin)
      order = create(:subscription)
      order.cancel!(by: admin)
      expect(order.reload).to have_attributes(status: "cancelled", cancelled_by: admin)
      expect(order.cancelled_at).to be_present

      paid = create(:subscription, :active)
      paid.expire!
      expect(paid.reload).to be_expired
      expect(paid.expired_at).to be_present
    end

    it "has readable labels" do
      subscription = build(:subscription, :annual)

      expect(subscription.period_label).to eq("Annual")
      expect(subscription.status_label).to eq("Waiting for payment")
      expect(subscription.payment_method_label).to eq("Bank transfer")
      expect(subscription.duration).to eq("12 months")
    end
  end

  it "finds orders by reference, e-mail or company" do
    order = create(:subscription, user: create(:user, :with_profile, email: "buyer@example.com", company: "Acme Kft."))
    create(:subscription)

    expect(described_class.search(order.reference)).to contain_exactly(order)
    expect(described_class.search("buyer@")).to contain_exactly(order)
    expect(described_class.search("acme")).to contain_exactly(order)
  end

  it "is deleted with its user" do
    create(:subscription, user: user)

    expect { user.destroy }.to change(described_class, :count).by(-1)
  end
end
