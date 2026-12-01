require "rails_helper"

RSpec.describe "Profile" do
  let(:user) { create(:user, :demo) }

  before { sign_in user }

  it "shows and updates the profile" do
    get profile_path
    expect(response).to have_http_status(:ok)

    get edit_profile_path
    expect(response).to have_http_status(:ok)

    patch profile_path, params: { user: { job_title: "Planner", company_size: "10-49" } }

    expect(response).to redirect_to(profile_path)
    expect(user.reload).to have_attributes(job_title: "Planner", company_size: "10-49")
  end

  describe "subscription panel" do
    it "offers the subscription to a demo user and names the missing profile fields" do
      get profile_path

      expect(response.body).to include("free <strong>demo</strong> version", new_subscription_path, pricing_path)
      expect(response.body).to include("To subscribe, complete your company profile")
      expect(response.body).not_to include("Request the full version")
    end

    it "shows an order waiting for payment with its pro-forma invoice" do
      order = create(:subscription, user: user)

      get profile_path

      expect(response.body).to include(order.reference, "is waiting for payment", subscription_path(order),
                                       cancel_subscription_path(order), "Orders and subscriptions")
    end

    it "shows the paid period and a renewal link" do
      paid = create(:subscription, :annual, :active, user: user)
      user.update!(tier: "full")

      get profile_path

      expect(response.body).to include("annual subscription", "paid until <strong>#{I18n.l(paid.ends_on)}</strong>", "Renew")
    end
  end

  describe "newsletter" do
    it "subscribes and unsubscribes from the profile form" do
      get edit_profile_path
      expect(response.body).to include("Send me the Auto-Forecast newsletter")

      patch profile_path, params: { user: { newsletter: "1" } }
      expect(user.reload).to be_newsletter
      expect(user.newsletter_subscribed_at).to be_present

      get profile_path
      expect(response.body).to include("subscribed since")

      patch profile_path, params: { user: { newsletter: "0" } }
      expect(user.reload).not_to be_newsletter
    end
  end

  describe "API token" do
    it "is not available on the demo tier" do
      post api_token_profile_path

      expect(flash[:alert]).to eq("API access is part of the full version.")
      expect(user.reload.api_token).to be_nil
    end

    context "on the full tier" do
      let(:user) { create(:user, :full) }

      it "is generated and revoked" do
        post api_token_profile_path
        expect(user.reload.api_token).to be_present

        delete api_token_profile_path
        expect(user.reload.api_token).to be_nil
      end
    end
  end
end
