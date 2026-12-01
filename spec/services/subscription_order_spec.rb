require "rails_helper"

RSpec.describe SubscriptionOrder do
  let(:user) { create(:user, :with_profile) }
  let!(:admin) { create(:user, :admin) }

  it "creates an order waiting for payment, e-mails the pro-forma and notifies the administrators" do
    subscription = nil
    expect { subscription = described_class.new(user, "annual").call }
      .to change(Subscription, :count).by(1)
      .and have_enqueued_mail(SubscriptionMailer, :pro_forma)
      .and have_enqueued_mail(AdminMailer, :subscription_ordered)

    expect(subscription).to be_pending_payment
    expect(subscription).to have_attributes(user: user, period: "annual", months: 12, amount: 99_000)
    expect(user).not_to be_full
  end

  it "requires a complete company profile" do
    user.update!(company_address: "")

    expect { described_class.new(user, "monthly").call }
      .to raise_error(SubscriptionOrder::Error, /complete your company profile/)
    expect(Subscription.count).to eq(0)
  end

  it "requires a known period" do
    expect { described_class.new(user, "weekly").call }.to raise_error(SubscriptionOrder::Error, /choose/)
  end

  it "allows only one order waiting for payment" do
    pending = create(:subscription, user: user)

    expect { described_class.new(user, "monthly").call }
      .to raise_error(SubscriptionOrder::Error, /#{pending.reference}/)
  end

  it "accepts a renewal while a subscription is active" do
    create(:subscription, :active, user: user)

    expect(described_class.new(user, "quarterly").call).to be_pending_payment
  end
end
