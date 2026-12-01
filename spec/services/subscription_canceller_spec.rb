require "rails_helper"

RSpec.describe SubscriptionCanceller do
  let(:admin) { create(:user, :admin) }
  let(:user) { create(:user, :with_profile) }

  it "lets the user cancel their own order without an e-mail" do
    order = create(:subscription, user: user)

    expect { described_class.new(order, by: user).call }.not_to have_enqueued_mail(SubscriptionMailer, :cancelled)

    expect(order.reload).to have_attributes(status: "cancelled", cancelled_by: user)
  end

  it "does not let a user cancel a paid subscription or someone else's order" do
    paid = create(:subscription, :active, user: user)
    other = create(:subscription)

    expect { described_class.new(paid, by: user).call }.to raise_error(SubscriptionCanceller::Error)
    expect { described_class.new(other, by: user).call }.to raise_error(SubscriptionCanceller::Error)
  end

  it "lets an administrator cancel an order and e-mails the user" do
    order = create(:subscription, user: user)

    expect { described_class.new(order, by: admin).call }
      .to have_enqueued_mail(SubscriptionMailer, :cancelled).with(order, false)

    expect(order.reload).to be_cancelled
  end

  it "moves the user back to demo when an administrator cancels the current paid subscription" do
    paid = create(:subscription, :active, user: user)
    user.update!(tier: "full")

    expect { described_class.new(paid, by: admin).call }
      .to have_enqueued_mail(SubscriptionMailer, :cancelled).with(paid, true)

    expect(user.reload).to be_demo
  end

  it "keeps the full version when another paid subscription covers today" do
    current = create(:subscription, :active, user: user)
    renewal = create(:subscription, :active, user: user, starts_on: current.ends_on + 1)
    user.update!(tier: "full")

    described_class.new(renewal, by: admin).call

    expect(user.reload).to be_full
  end

  it "cannot cancel an expired subscription" do
    expect { described_class.new(create(:subscription, :expired), by: admin).call }
      .to raise_error(SubscriptionCanceller::Error)
  end
end
