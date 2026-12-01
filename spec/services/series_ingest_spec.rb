require "rails_helper"

RSpec.describe SeriesIngest do
  let(:scenario) { create(:scenario, user: create(:user, :full)) }

  def row(code, period, value, name: "Product #{code}", group: nil)
    { product_code: code, product_name: name, period: period, value: value, group_code: group }
  end

  def series(product)
    product.observations.reload.to_h { |o| [o.period.strftime("%Y-%m"), [o.value.to_f, o.interpolated]] }
  end

  describe "append mode" do
    let!(:existing) do
      create(:product, scenario: scenario, code: "P-1", name: "Old name", values: [10, 20, 30], start: Date.new(2024, 1, 1))
    end

    it "adds new products and months and overwrites existing months" do
      rows = [row("P-1", "2024-03", 35, name: "Water"), row("P-1", "2024-04", 40, name: "Water"),
              row("P-2", "2024-01", 5), row("P-2", "2024-02", 6)]

      stats = described_class.new(scenario, rows, mode: "append").call

      expect(stats.products_created).to eq(1)
      expect(stats.products_updated).to eq(1)
      expect(stats.observations).to eq(4)
      expect(scenario.products.pluck(:code)).to eq(%w[P-1 P-2])
      expect(series(existing)).to eq("2024-01" => [10.0, false], "2024-02" => [20.0, false],
                                     "2024-03" => [35.0, false], "2024-04" => [40.0, false])
      expect(existing.reload.name).to eq("Water")
    end

    it "accepts rows as stored on an upload (string keys and YYYY-MM periods)" do
      rows = [{ "product_code" => "P-1", "product_name" => "Water", "period" => "2024-04", "value" => 41.5,
                "group_code" => nil }]

      described_class.new(scenario, rows, mode: "append").call

      expect(series(existing)["2024-04"]).to eq([41.5, false])
    end
  end

  describe "replace mode" do
    it "replaces the plan's data with the rows" do
      kept = create(:product, scenario: scenario, code: "P-1", values: [10, 20, 30], start: Date.new(2024, 1, 1))
      create(:product, scenario: scenario, code: "P-2", values: [1, 2])

      stats = described_class.new(scenario, [row("P-1", "2024-06", 60), row("P-1", "2024-07", 70)],
                                  mode: "replace").call

      expect(scenario.products.pluck(:code)).to eq(%w[P-1])
      expect(series(kept)).to eq("2024-06" => [60.0, false], "2024-07" => [70.0, false])
      expect(stats.products_updated).to eq(1)
      expect(stats.products_created).to eq(0)
    end
  end

  describe "gap filling" do
    it "fills missing months by linear interpolation and flags them" do
      stats = described_class.new(scenario, [row("P-1", "2024-01", 100), row("P-1", "2024-04", 160)]).call

      product = scenario.products.find_by!(code: "P-1")
      expect(stats.interpolated).to eq(2)
      expect(series(product)).to eq("2024-01" => [100.0, false], "2024-02" => [120.0, true],
                                    "2024-03" => [140.0, true], "2024-04" => [160.0, false])
    end

    it "recalculates interpolated months when a real value arrives" do
      described_class.new(scenario, [row("P-1", "2024-01", 100), row("P-1", "2024-04", 160)]).call

      stats = described_class.new(scenario, [row("P-1", "2024-02", 130)], mode: "append").call

      product = scenario.products.find_by!(code: "P-1")
      expect(stats.interpolated).to eq(1)
      expect(series(product)).to eq("2024-01" => [100.0, false], "2024-02" => [130.0, false],
                                    "2024-03" => [145.0, true], "2024-04" => [160.0, false])
    end

    it "does not interpolate a continuous series" do
      stats = described_class.new(scenario, [row("P-1", "2024-01", 1), row("P-1", "2024-02", 2)]).call

      expect(stats.interpolated).to eq(0)
    end
  end

  it "creates missing groups and assigns the products" do
    create(:product_group, scenario: scenario, code: "BEV")
    rows = [row("P-1", "2024-01", 1, group: "BEV"), row("P-2", "2024-01", 2, group: "SNACK")]

    stats = described_class.new(scenario, rows).call

    expect(stats.groups_created).to eq(1)
    expect(scenario.product_groups.pluck(:code)).to eq(%w[BEV SNACK])
    expect(scenario.products.map { |p| p.product_group.code }).to eq(%w[BEV SNACK])
  end
end
