require "rails_helper"

RSpec.describe BillingPeriod do
  it "offers monthly, quarterly and annual periods at the default prices" do
    periods = described_class.all

    expect(periods.map(&:key)).to eq(%w[monthly quarterly annual])
    expect(periods.map(&:months)).to eq([1, 3, 12])
    expect(periods.map(&:price)).to eq([9_900, 26_900, 99_000])
    expect(periods.map(&:currency).uniq).to eq(["HUF"])
    expect(periods.map(&:duration)).to eq(["1 month", "3 months", "12 months"])
  end

  it "computes the monthly equivalent and the saving against the monthly price" do
    quarterly = described_class.find("quarterly")
    annual = described_class.find(:annual)

    expect(quarterly.monthly_equivalent).to eq(BigDecimal("8966.67"))
    expect(quarterly.price_at_monthly_rate).to eq(29_700)
    expect(quarterly.savings).to eq(2_800)
    expect(quarterly.savings_percent).to eq(9)

    expect(annual.monthly_equivalent).to eq(8_250)
    expect(annual.savings).to eq(19_800)
    expect(annual.savings_percent).to eq(17)

    expect(described_class.find("monthly").savings).to eq(0)
  end

  it "follows the prices and the currency set by an administrator" do
    AppSetting.set(:price_annual, "120000")
    AppSetting.set(:subscription_currency, "EUR")

    annual = described_class.find("annual")
    expect(annual.price).to eq(120_000)
    expect(annual.currency).to eq("EUR")
    expect(annual.savings).to eq(0)
  end

  it "does not know other periods" do
    expect(described_class.find("weekly")).to be_nil
    expect { described_class.new("weekly") }.to raise_error(ArgumentError)
  end
end
