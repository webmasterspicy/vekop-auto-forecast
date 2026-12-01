require "rails_helper"

RSpec.describe ReportBuilder do
  let(:scenario) { create(:scenario, user: create(:user, :full), horizon: 6) }
  let(:beverages) { create(:product_group, scenario: scenario, code: "BEV", name: "Beverages") }
  # 2023-01 .. 2024-12: 10 a month in 2023, 20 a month in 2024
  let!(:steady) do
    create(:product, scenario: scenario, code: "A-1", product_group: beverages,
                     values: Array.new(12, 10) + Array.new(12, 20), start: Date.new(2023, 1, 1))
  end
  # 2023-01 .. 2024-12: 40 a month
  let!(:falling) do
    create(:product, scenario: scenario, code: "C-1", product_group: beverages,
                     values: Array.new(24, 40), start: Date.new(2023, 1, 1))
  end
  # launched in 2024-01: no full previous-year interval, not in a group
  let!(:launched) do
    create(:product, scenario: scenario, code: "B-1", values: Array.new(12, 50), start: Date.new(2024, 1, 1))
  end

  before do
    run = finished_run(scenario)
    start = Date.new(2025, 1, 1)
    add_result(run, steady, start: start, engine: Array.new(6, 30), accuracy: 4.0, user_values: { 1 => 50 })
    add_result(run, falling, start: start, engine: Array.new(6, 25), accuracy: 30.0)
    add_result(run, launched, start: start, engine: Array.new(6, 50), accuracy: 12.0)
  end

  let(:plan) { ScenarioPlan.new(scenario) }
  # 2024-11, 2024-12 are actuals; 2025-01, 2025-02 come from the plan
  let(:report) { described_class.new(plan, from: Date.new(2024, 11, 1), to: Date.new(2025, 2, 1)) }

  def line(code) = report.product_lines.find { |l| l.code == code }

  it "labels the interval and the same interval a year earlier" do
    expect(report.months.size).to eq(4)
    expect(report.interval_label).to eq("2024-11 – 2025-02")
    expect(report.previous_label).to eq("2023-11 – 2024-02")
  end

  describe "interval sums" do
    it "uses the actual where there is one and the plan (incl. corrections) otherwise" do
      expect(line("A-1").current).to eq(20 + 20 + 30 + 50)
      expect(line("A-1").actual_months).to eq(2)
      expect(line("A-1").plan_months).to eq(2)
      expect(line("A-1").previous).to eq(10 + 10 + 20 + 20)
    end

    it "sums whatever the previous year has, even if it is incomplete" do
      expect(line("B-1").current).to eq(200)
      expect(line("B-1").previous).to eq(100)
    end
  end

  describe "like-for-like change" do
    it "is calculated for products with full previous-year coverage" do
      expect(line("A-1").change_pct).to be_within(1e-9).of(100.0)
      expect(line("C-1").change_pct).to be_within(1e-9).of(-18.75)
    end

    it "is not calculated for a product without a full previous-year interval" do
      expect(line("B-1").change_pct).to be_nil
    end

    it "only compares comparable products in the group and total lines" do
      group = report.group_lines.find { |l| l.code == "BEV" }
      expect(group.current).to eq(120 + 130)
      expect(group.change_pct).to be_within(1e-9).of((250.0 - 220) / 220 * 100)

      total = report.total_line
      expect(total.current).to eq(120 + 130 + 200)
      expect(total.previous).to eq(60 + 160 + 100)
      expect(total.change_pct).to be_within(1e-9).of((250.0 - 220) / 220 * 100)

      expect(report.ungrouped_line.current).to eq(200)
      expect(report.ungrouped_line.change_pct).to be_nil
    end
  end

  describe "top lists" do
    it "ranks rising, falling, volume and worst accuracy" do
      expect(report.top_rising.map(&:code)).to eq(%w[A-1])
      expect(report.top_falling.map(&:code)).to eq(%w[C-1])
      expect(report.top_volume.map(&:code)).to eq(%w[B-1 C-1 A-1])
      expect(report.worst_accuracy.map(&:code)).to eq(%w[C-1 B-1 A-1])
    end
  end

  describe "interval" do
    it "defaults to the forecast horizon" do
      report = described_class.new(plan)

      expect([report.from, report.to]).to eq([Date.new(2025, 1, 1), Date.new(2025, 6, 1)])
    end

    it "swaps a reversed interval" do
      report = described_class.new(plan, from: Date.new(2025, 3, 15), to: Date.new(2025, 1, 1))

      expect([report.from, report.to]).to eq([Date.new(2025, 1, 1), Date.new(2025, 3, 1)])
    end
  end

  it "returns monthly totals for the chart" do
    totals = report.monthly_totals

    expect(totals[:periods].first).to eq(Date.new(2023, 11, 1))
    expect(totals[:periods].last).to eq(Date.new(2025, 2, 1))
    expect(totals[:actual].last).to be_nil
    expect(totals[:plan].last).to eq(50 + 25 + 50)
  end
end
