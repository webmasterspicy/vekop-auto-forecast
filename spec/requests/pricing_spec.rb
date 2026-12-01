require "rails_helper"

RSpec.describe "Pricing page" do
  it "is public and compares the demo with the three subscription periods" do
    get pricing_path

    expect(response).to have_http_status(:ok)
    body = response.body
    expect(body).to include("Demo", "Free", "9 900 HUF", "26 900 HUF", "99 000 HUF")
    expect(body).to include("8 250 HUF per month", "save 19 800 HUF (17%)", "save 2 800 HUF (9%)")
    expect(body).to include(new_subscription_path(period: "annual"), new_user_registration_path)
    expect(body).to include("Graphical planner", "API for connecting your ERP system")
  end

  it "is linked from the navigation bar and the landing page" do
    get root_path

    expect(response.body).to include(%(href="#{pricing_path}"))
  end

  it "shows the prices set by an administrator" do
    AppSetting.set(:price_monthly, "12000")
    AppSetting.set(:subscription_currency, "EUR")

    get pricing_path

    expect(response.body).to include("12 000 EUR")
  end

  context "signed in" do
    let(:user) { create(:user, :with_profile) }

    before { sign_in user }

    it "points to an order waiting for payment" do
      order = create(:subscription, user: user)

      get pricing_path

      expect(response.body).to include("is waiting for payment", subscription_path(order))
    end

    it "shows until when the current subscription runs" do
      create(:subscription, :active, user: user)

      get pricing_path

      expect(response.body).to include("subscription runs until", I18n.l(user.subscribed_until))
    end
  end
end
