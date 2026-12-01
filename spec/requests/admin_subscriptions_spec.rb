require "rails_helper"

RSpec.describe "Admin: subscriptions" do
  let(:admin) { create(:user, :admin) }
  let(:buyer) { create(:user, :with_profile, email: "buyer@example.com") }
  let!(:order) { create(:subscription, :annual, user: buyer) }

  it "is only for administrators" do
    sign_in buyer

    get admin_subscriptions_path
    expect(response).to redirect_to(root_path)

    post record_payment_admin_subscription_path(order), params: { paid_on: Date.current.iso8601 }
    expect(order.reload).to be_pending_payment
  end

  context "as an administrator" do
    before { sign_in admin }

    it "lists orders, filters by status and finds an order by its payment reference" do
      paid = create(:subscription, :active, user: create(:user, :with_profile, email: "paid@example.com"))

      get admin_subscriptions_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(order.reference, paid.reference, "Waiting for payment (1)", "Active (1)")
      expect(response.body).to include("The bank account is not set")

      get admin_subscriptions_path(status: "pending_payment")
      expect(response.body).to include(order.reference)
      expect(response.body).not_to include(paid.reference)

      get admin_subscriptions_path(q: paid.reference)
      expect(response.body).to include("paid@example.com")
      expect(response.body).not_to include("buyer@example.com")
    end

    it "records a payment: the subscription becomes active, the user full and is e-mailed" do
      get admin_subscription_path(order)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Record payment", "99 000 HUF", "Example Kft.")

      expect do
        post record_payment_admin_subscription_path(order), params: { paid_on: Date.current.iso8601, note: "statement 3" }
      end.to have_enqueued_mail(SubscriptionMailer, :payment_received).with(order)

      expect(response).to redirect_to(admin_subscription_path(order))
      expect(flash[:notice]).to include("buyer@example.com has the full version from #{I18n.l(Date.current)}")
      expect(order.reload).to have_attributes(status: "active", paid_on: Date.current, recorded_by: admin,
                                              payment_note: "statement 3")
      expect(buyer.reload).to be_full
    end

    it "shows the reason when the payment date is not acceptable" do
      post record_payment_admin_subscription_path(order), params: { paid_on: (Date.current + 3).iso8601 }

      expect(flash[:alert]).to eq("The payment date cannot be in the future.")
      expect(order.reload).to be_pending_payment

      post record_payment_admin_subscription_path(order), params: { paid_on: "not a date" }
      expect(flash[:alert]).to eq("Please enter the payment date.")
    end

    it "cancels an order and e-mails the user" do
      expect { post cancel_admin_subscription_path(order) }
        .to have_enqueued_mail(SubscriptionMailer, :cancelled).with(order, false)

      expect(order.reload).to be_cancelled
      expect(order.cancelled_by).to eq(admin)
    end

    it "cancels a paid subscription and moves the user back to demo" do
      order.update!(status: "cancelled")
      paid = create(:subscription, :active, user: buyer)
      buyer.update!(tier: "full")

      post cancel_admin_subscription_path(paid)

      expect(paid.reload).to be_cancelled
      expect(buyer.reload).to be_demo
    end

    it "shows the orders waiting for payment on the dashboard and in the navigation" do
      get admin_root_path

      expect(response.body).to include("Orders waiting for payment", order.reference, "Record payment")
      expect(response.body).to include(%(title="Orders waiting for payment">1</span>))
    end

    it "shows the subscription history on the user page" do
      create(:subscription, :expired, user: buyer)

      get admin_user_path(buyer)

      expect(response.body).to include("Subscription", order.reference, "Expired", "Waiting for payment")
    end
  end
end
