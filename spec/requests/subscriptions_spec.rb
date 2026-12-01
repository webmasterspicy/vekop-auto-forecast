require "rails_helper"

RSpec.describe "Subscribing to the full version" do
  let(:user) { create(:user, :with_profile, email: "buyer@example.com") }

  it "sends a signed-out visitor to the sign-in page" do
    get new_subscription_path(period: "annual")

    expect(response).to redirect_to(new_user_session_path)
  end

  context "signed in" do
    before { sign_in user }

    it "goes from choosing a period through confirmation to an order with a pro-forma invoice" do
      admin = create(:user, :admin)

      get new_subscription_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("choose a period", "Quarterly", "26 900 HUF")

      get new_subscription_path(period: "annual")
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Confirm your order", "Annual subscription (12 months)", "99 000 HUF",
                                       "Example Kft.", "Place order")

      expect { post subscriptions_path, params: { period: "annual" } }
        .to change(user.subscriptions, :count).by(1)
        .and have_enqueued_mail(SubscriptionMailer, :pro_forma)
        .and have_enqueued_mail(AdminMailer, :subscription_ordered).with(admin, anything)

      order = user.subscriptions.last
      expect(order).to be_pending_payment
      expect(response).to redirect_to(subscription_path(order))

      follow_redirect!
      expect(response.body).to include("Pro-forma invoice", order.reference, "Waiting for payment", "99 000 HUF")
      expect(user.reload).to be_demo
    end

    it "e-mails the pro-forma invoice to the user" do
      perform_enqueued_jobs { post subscriptions_path, params: { period: "monthly" } }

      mail = ActionMailer::Base.deliveries.find { |m| m.to == ["buyer@example.com"] }
      expect(mail.subject).to start_with("Pro-forma invoice AF-")
      expect(mail.body.decoded).to include("9 900 HUF", user.subscriptions.last.reference)
    end

    it "asks for the company profile first and continues the order after saving it" do
      user.update!(phone: "", industry: "")

      get new_subscription_path(period: "quarterly")
      expect(response).to redirect_to(edit_profile_path(subscribe: "quarterly"))
      expect(flash[:alert]).to include("complete your company profile")

      post subscriptions_path, params: { period: "quarterly" }
      expect(response).to redirect_to(edit_profile_path(subscribe: "quarterly"))
      expect(user.subscriptions).to be_empty

      get edit_profile_path(subscribe: "quarterly")
      expect(response.body).to include("To subscribe to the full version")

      patch profile_path, params: { subscribe: "quarterly", user: { phone: "+36 1 555 0000", industry: "Retail" } }
      expect(response).to redirect_to(new_subscription_path(period: "quarterly"))
    end

    it "rejects an unknown period" do
      get new_subscription_path(period: "weekly")
      expect(response.body).to include("choose a period")

      post subscriptions_path, params: { period: "weekly" }
      expect(response).to redirect_to(new_subscription_path)
      expect(flash[:alert]).to eq("Please choose a subscription period.")
    end

    it "allows one order waiting for payment at a time" do
      order = create(:subscription, user: user)

      get new_subscription_path
      expect(response).to redirect_to(subscription_path(order))

      expect { post subscriptions_path, params: { period: "annual" } }.not_to change(Subscription, :count)
      expect(flash[:alert]).to include(order.reference)
    end

    it "presents an order placed during an active subscription as a renewal" do
      current = create(:subscription, :active, user: user)

      get new_subscription_path(period: "monthly")

      expect(response.body).to include("renewal", I18n.l(current.ends_on + 1))
    end

    it "lets the user cancel an order waiting for payment" do
      order = create(:subscription, user: user)

      post cancel_subscription_path(order)

      expect(response).to redirect_to(profile_path(anchor: "upgrade"))
      expect(order.reload).to be_cancelled
    end

    it "does not let the user cancel a paid subscription" do
      paid = create(:subscription, :active, user: user)

      post cancel_subscription_path(paid)

      expect(paid.reload).to be_active
      expect(flash[:alert]).to eq("You are not allowed to do that.")
    end

    it "does not show other users' orders" do
      other = create(:subscription)

      get subscription_path(other)

      expect(response).to redirect_to(root_path)
      post cancel_subscription_path(other)
      expect(other.reload).to be_pending_payment
    end
  end
end
