require "rails_helper"

RSpec.describe AppSetting do
  before do
    described_class.delete_all
    described_class.reset_cache
  end

  describe ".get" do
    it "returns the defaults when nothing is stored" do
      expect(described_class.get(:default_horizon)).to eq(12)
      expect(described_class.get(:max_horizon)).to eq(24)
      expect(described_class.get(:demo_max_products)).to eq(1)
      expect(described_class.get(:accuracy_green_below)).to eq(10)
      expect(described_class.get(:accuracy_amber_below)).to eq(25)
      expect(described_class.get(:fiscal_year_start_month)).to eq(1)
      expect(described_class.get("currency")).to eq("HUF")
    end

    it "has subscription prices and payment details, with the bank details left empty to fill in" do
      expect(described_class.get(:subscription_currency)).to eq("HUF")
      expect(%i[price_monthly price_quarterly price_annual].map { |key| described_class.get(key) })
        .to eq([9_900, 26_900, 99_000])
      expect(described_class.get(:payment_due_days)).to eq(8)
      expect(described_class.get(:seller_name)).to eq("Spicy Analytics Kft.")
      expect(%i[bank_account bank_name seller_address].map { |key| described_class.get(key) }).to all(eq(""))
      expect(described_class.get(:payment_instructions)).to include("payment reference")
      expect(described_class::DEFINITIONS["bank_account"].section).to eq("Subscription and payment")
    end

    it "keeps multi-line text and validates prices" do
      described_class.set(:payment_instructions, "Line one\nLine two")
      expect(described_class.get(:payment_instructions)).to eq("Line one\nLine two")

      expect(described_class.set(:price_annual, "-5").errors[:value]).to include("must be between 0 and 100000000")
      expect(described_class.set(:price_annual, "99 000").errors[:value]).to include("must be a number")
    end

    it "raises for an unknown key" do
      expect { described_class.get(:colour) }.to raise_error(KeyError)
    end

    it "casts stored values to the setting's type" do
      described_class.set(:default_horizon, "6")
      described_class.set(:accuracy_green_below, "12.5")
      described_class.set(:currency, "EUR")

      expect(described_class.get(:default_horizon)).to eq(6)
      expect(described_class.get(:accuracy_green_below)).to eq(12.5)
      expect(described_class.get(:currency)).to eq("EUR")
    end

    it "falls back to the default when a stored value cannot be cast" do
      described_class.set(:max_horizon, 12).update_column(:value, "twelve")
      described_class.reset_cache

      expect(described_class.get(:max_horizon)).to eq(24)
    end

    it "sees a new value right after it is saved (the cache is reset on commit)" do
      expect(described_class.get(:max_horizon)).to eq(24)

      described_class.set(:max_horizon, 12)

      expect(described_class.get(:max_horizon)).to eq(12)
    end
  end

  describe ".set and range validation" do
    it "saves a value inside the range" do
      setting = described_class.set(:max_horizon, 18)

      expect(setting).to be_persisted
      expect(setting.value).to eq("18")
      expect(setting.definition.label).to eq("Maximum forecast horizon (months)")
    end

    it "rejects values outside the range" do
      [0, 25].each do |value|
        setting = described_class.set(:max_horizon, value)

        expect(setting).not_to be_persisted
        expect(setting.errors[:value]).to include("must be between 1 and 24")
      end
      expect(described_class.set(:accuracy_green_below, "100.5").errors[:value]).to include("must be between 0 and 100")
    end

    it "rejects values that are not numbers" do
      expect(described_class.set(:max_horizon, "twelve").errors[:value]).to include("must be a number")
      expect(described_class.set(:max_horizon, "6.5").errors[:value]).to include("must be a number")
    end

    it "accepts any text for string settings" do
      expect(described_class.set(:currency, "kHUF")).to be_persisted
    end

    it "only accepts known keys" do
      setting = described_class.new(key: "colour", value: "red")

      expect(setting).not_to be_valid
      expect(setting.errors[:key]).to be_present
    end
  end
end
