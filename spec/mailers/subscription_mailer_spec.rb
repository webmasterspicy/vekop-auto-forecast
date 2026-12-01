require "rails_helper"

RSpec.describe SubscriptionMailer do
  let(:user) { create(:user, :with_profile, name: "Anna Planner", email: "anna@example.com", company_tax_number: "12345678-2-42") }
  let(:order) { create(:subscription, :annual, user: user, reference: "AF-2026-654321", payment_due_on: Date.new(2026, 12, 9)) }

  describe "#pro_forma" do
    it "contains the amount, period, reference, buyer and payment instructions" do
      mail = described_class.pro_forma(order)

      expect(mail.to).to eq(["anna@example.com"])
      expect(mail.subject).to eq("Pro-forma invoice AF-2026-654321: Auto-Forecast full version, annual subscription")
      body = mail.body.decoded
      expect(body).to include("99 000 HUF", "annual subscription (12 months)", "AF-2026-654321", "2026-12-09",
                              "Example Kft.", "12345678-2-42", "Spicy Analytics Kft.", "quote the payment reference",
                              "not a tax invoice", "/subscriptions/#{order.id}")
    end

    it "says the bank details follow while they are not set, and prints them once they are" do
      expect(described_class.pro_forma(order).body.decoded).to include("we will send you the bank details separately")

      AppSetting.set(:bank_name, "Example Bank Zrt.")
      AppSetting.set(:bank_account, "HU42 1177 3016 1111 1018 0000 0000")
      AppSetting.set(:seller_address, "1027 Budapest, Main street 1.")

      body = described_class.pro_forma(order).body.decoded
      expect(body).to include("Example Bank Zrt.", "HU42 1177 3016 1111 1018 0000 0000", "1027 Budapest, Main street 1.")
      expect(body).not_to include("separately")
    end

    it "explains a renewal" do
      create(:subscription, :active, user: user, paid_on: Date.current - 5)
      current_end = user.subscribed_until

      body = described_class.pro_forma(order).body.decoded

      expect(body).to include("runs until", I18n.l(current_end), I18n.l(current_end + 1))
    end
  end

  it "confirms the payment with the paid period" do
    paid = create(:subscription, :active, user: user, paid_on: Date.new(2026, 12, 1))

    mail = described_class.payment_received(paid)

    expect(mail.subject).to eq("Payment received: your full version is active until 2026-12-31")
    expect(mail.body.decoded).to include("9 900 HUF", "2026-12-01", "2026-12-31")
  end

  it "reminds the user before the subscription ends with a renewal link" do
    paid = create(:subscription, :quarterly, :active, user: user, paid_on: Date.new(2026, 10, 1))

    mail = described_class.renewal_reminder(paid)

    expect(mail.subject).to eq("Your Auto-Forecast subscription ends on 2026-12-31")
    expect(mail.body.decoded).to include("/subscriptions/new?period=quarterly", "/pricing")
  end

  it "tells the user the subscription has ended" do
    mail = described_class.expired(create(:subscription, :expired, user: user))

    expect(mail.subject).to eq("Your Auto-Forecast subscription has ended")
    expect(mail.body.decoded).to include("demo", "/pricing")
  end

  it "tells the user an administrator cancelled an order or a subscription" do
    expect(described_class.cancelled(order).subject).to eq("Your order AF-2026-654321 has been cancelled")
    expect(described_class.cancelled(order).body.decoded).to include("Please do not pay")

    paid = create(:subscription, :active, user: user)
    mail = described_class.cancelled(paid, true)
    expect(mail.subject).to eq("Your subscription #{paid.reference} has been cancelled")
    expect(mail.body.decoded).to include("now on the free <strong>demo</strong> version")
  end
end
