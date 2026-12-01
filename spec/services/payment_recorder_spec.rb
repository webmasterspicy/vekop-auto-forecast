require "rails_helper"

RSpec.describe PaymentRecorder do
  let(:admin) { create(:user, :admin) }
  let(:user) { create(:user, :with_profile) }
  let(:order) { create(:subscription, :annual, user: user) }

  def record(subscription = order, paid_on: Date.current, today: Date.current)
    described_class.new(subscription, paid_on: paid_on, note: "statement 7", recorded_by: admin, today: today).call
  end

  it "activates the subscription from the payment date, makes the user full and e-mails the user" do
    expect { record }.to have_enqueued_mail(SubscriptionMailer, :payment_received).with(order)

    expect(order.reload).to have_attributes(status: "active", paid_on: Date.current, starts_on: Date.current,
                                            ends_on: Date.current.advance(years: 1) - 1, recorded_by: admin,
                                            payment_note: "statement 7")
    expect(user.reload).to be_full
  end

  it "extends a renewal from the end of the current subscription" do
    current = create(:subscription, :active, user: user, paid_on: Date.current - 20)
    user.update!(tier: "full")

    record

    expect(order.reload.starts_on).to eq(current.ends_on + 1)
    expect(user.subscribed_until).to eq(current.ends_on.advance(years: 1))
  end

  it "accepts a payment that arrived earlier than today" do
    travel_to(Time.zone.local(2026, 12, 10, 12)) do
      order = create(:subscription, user: user)
      record(order, paid_on: Date.new(2026, 12, 10), today: Date.new(2026, 12, 12))

      expect(order.reload.ends_on).to eq(Date.new(2027, 1, 9))
    end
  end

  it "refuses a future payment date, one before the order and a missing date" do
    expect { record(paid_on: Date.current + 1) }.to raise_error(PaymentRecorder::Error, /future/)
    expect { record(paid_on: order.created_at.to_date - 1) }.to raise_error(PaymentRecorder::Error, /before the order/)
    expect { record(paid_on: nil) }.to raise_error(PaymentRecorder::Error, /payment date/)
    expect(order.reload).to be_pending_payment
  end

  it "refuses an order that is not waiting for payment" do
    cancelled = create(:subscription, :cancelled, user: user)

    expect { record(cancelled) }.to raise_error(PaymentRecorder::Error, /waiting for payment/)
    expect(user.reload).to be_demo
  end
end
