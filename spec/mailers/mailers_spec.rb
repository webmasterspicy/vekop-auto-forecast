require "rails_helper"

RSpec.describe "E-mails" do
  let(:user) { create(:user, :with_profile, name: "Anna Planner", email: "anna@example.com") }

  describe UserMailer do
    it "welcomes a confirmed user" do
      mail = described_class.welcome(user)

      expect(mail.to).to eq(["anna@example.com"])
      expect(mail.subject).to eq("Welcome to Auto-Forecast")
      expect(mail.body.decoded).to include("Anna Planner")
    end

    it "sends a link to set the password when an administrator has created the account" do
      mail = described_class.account_created(user, "raw-token-123")

      expect(mail.to).to eq(["anna@example.com"])
      expect(mail.subject).to eq("Your Auto-Forecast account has been created")
      body = mail.body.decoded
      expect(body).to include("/users/password/edit?reset_password_token=raw-token-123", "valid for 6 hours",
                              "Forgot your password?", "/users/password/new")
    end

    it "announces a tier change in both directions" do
      expect(described_class.tier_changed(build(:user, :full)).subject).to eq("Your full version is active")
      expect(described_class.tier_changed(build(:user, :demo)).subject)
        .to eq("Your account has been changed to the demo version")
    end
  end

  describe AdminMailer do
    it "tells an administrator about a new order" do
      admin = create(:user, :admin, email: "boss@example.com")
      order = create(:subscription, :annual, user: user, reference: "AF-2026-123456")

      mail = described_class.subscription_ordered(admin, order)

      expect(mail.to).to eq(["boss@example.com"])
      expect(mail.subject).to eq("New order AF-2026-123456: Anna Planner (Example Kft.), annual, 99 000 HUF")
      expect(mail.body.decoded).to include("/admin/subscriptions/#{order.id}", "1111 Budapest, Teszt utca 1.")
    end
  end

  describe ForecastMailer do
    let(:scenario) { create(:scenario, user: user, name: "Sales plan") }

    it "reports a finished run with its methods and accuracy" do
      create(:product, :seasonal_36, scenario: scenario, code: "W-1")
      create(:product, :too_short, scenario: scenario, code: "S-1")
      run = run_forecast!(scenario)

      mail = described_class.run_finished(run)

      expect(mail.to).to eq(["anna@example.com"])
      expect(mail.subject).to eq("Your forecast for \"Sales plan\" is ready")
      body = mail.body.decoded
      expect(body).to include("W-1", "S-1", "manual planning required", "/plans/#{scenario.id}")
    end

    it "sends nothing for a run without a user" do
      run = create(:forecast_run, :finished, scenario: scenario, user: nil)

      expect(described_class.run_finished(run).message).to be_a(ActionMailer::Base::NullMail)
    end
  end
end
