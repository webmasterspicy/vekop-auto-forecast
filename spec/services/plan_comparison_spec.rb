require "rails_helper"

RSpec.describe PlanComparison do
  let(:user) { create(:user, :full) }
  let(:start) { Date.new(2025, 1, 1) }

  # Plan A: actuals 2024-01 .. 2024-12, forecast 2025-01 .. 2025-06
  let(:scenario_a) { create(:scenario, user: user, name: "Plan A", horizon: 6) }
  # Plan B (archived): A-1 has one more actual (2025-01), C-1 is missing, D-1 is new
  let(:scenario_b) { create(:scenario, :archived, user: user, name: "Plan B", horizon: 6) }

  before do
    bev_a = create(:product_group, scenario: scenario_a, code: "BEV", name: "Beverages")
    food_a = create(:product_group, scenario: scenario_a, code: "FOOD", name: "Food")
    a1 = create(:product, scenario: scenario_a, code: "A-1", name: "Water", product_group: bev_a, values: Array.new(12, 10), start: Date.new(2024, 1, 1))
    b1 = create(:product, scenario: scenario_a, code: "B-1", name: "Bread", product_group: food_a, values: Array.new(12, 20), start: Date.new(2024, 1, 1))
    c1 = create(:product, scenario: scenario_a, code: "C-1", name: "Candles", values: Array.new(12, 5), start: Date.new(2024, 1, 1))
    run_a = finished_run(scenario_a)
    add_result(run_a, a1, start: start, engine: Array.new(6, 30), user_values: { 1 => 50 })
    add_result(run_a, b1, start: start, engine: Array.new(6, 40))
    add_result(run_a, c1, start: start, engine: Array.new(6, 5))

    bev_b = create(:product_group, scenario: scenario_b, code: "BEV", name: "Beverages and drinks")
    food_b = create(:product_group, scenario: scenario_b, code: "FOOD", name: "Food")
    new_b = create(:product_group, scenario: scenario_b, code: "NEW", name: "New lines")
    a1_b = create(:product, scenario: scenario_b, code: "A-1", name: "Water", product_group: bev_b, values: Array.new(12, 10) + [35], start: Date.new(2024, 1, 1))
    b1_b = create(:product, scenario: scenario_b, code: "B-1", name: "Bread", product_group: food_b, values: Array.new(12, 20), start: Date.new(2024, 1, 1))
    d1_b = create(:product, scenario: scenario_b, code: "D-1", name: "Dates", product_group: new_b, values: Array.new(12, 7), start: Date.new(2024, 1, 1))
    run_b = finished_run(scenario_b)
    add_result(run_b, a1_b, start: start >> 1, engine: Array.new(6, 33))
    add_result(run_b, b1_b, start: start, engine: Array.new(6, 45))
    add_result(run_b, d1_b, start: start, engine: Array.new(6, 8))
  end

  let(:plan_a) { ScenarioPlan.new(scenario_a) }
  let(:plan_b) { ScenarioPlan.new(scenario_b) }
  let(:comparison) { described_class.new(plan_a, plan_b, from: start, to: start >> 1) }

  def product(code) = comparison.product_lines.find { |l| l.code == code }
  def group(code) = comparison.group_lines.find { |l| l.code == code }

  describe "interval sums" do
    it "uses the actual where there is one and the plan (incl. corrections) otherwise, in both plans" do
      # A: 30 + 50 (corrected); B: 35 (actual) + 33 (plan)
      expect(product("A-1")).to have_attributes(value_a: 80.0, value_b: 68.0, difference: -12.0)
      expect(product("A-1").difference_pct).to be_within(1e-9).of(-15.0)
      expect(product("B-1")).to have_attributes(value_a: 80.0, value_b: 90.0, difference: 10.0)
      expect(product("B-1").difference_pct).to be_within(1e-9).of(12.5)
    end

    it "matches the products by code and lists the products that are only in one plan" do
      expect(comparison.product_lines.map(&:code)).to eq(%w[A-1 B-1 C-1 D-1])

      expect(product("C-1")).to have_attributes(in_a?: true, in_b?: false, only_in: :a, value_a: 10.0, value_b: nil,
                                                difference: -10.0, difference_pct: nil)
      expect(product("D-1")).to have_attributes(in_a?: false, in_b?: true, only_in: :b, value_a: nil, value_b: 16.0,
                                                difference: 16.0, difference_pct: nil)
      expect(comparison.only_in_a.map(&:code)).to eq(%w[C-1])
      expect(comparison.only_in_b.map(&:code)).to eq(%w[D-1])
    end

    it "matches the groups by code, with the products outside any group last" do
      expect(comparison.group_lines.map(&:code)).to eq(%w[BEV FOOD NEW –])

      expect(group("BEV")).to have_attributes(value_a: 80.0, value_b: 68.0, name: "Beverages", name_b: "Beverages and drinks")
      expect(group("FOOD")).to have_attributes(value_a: 80.0, value_b: 90.0, name_b: nil)
      expect(group("NEW")).to have_attributes(only_in: :b, value_b: 16.0)
      expect(group("–")).to have_attributes(only_in: :a, value_a: 10.0, name: "Not in a group")
    end

    it "compares the totals" do
      total = comparison.total_line

      expect(total).to have_attributes(code: "TOTAL", value_a: 170.0, value_b: 174.0, difference: 4.0)
      expect(total.difference_pct).to be_within(1e-9).of(4.0 / 170 * 100)
    end
  end

  it "returns the monthly totals of both plans for the chart" do
    totals = comparison.monthly_totals

    expect(totals[:periods]).to eq([start, start >> 1])
    expect(totals[:a]).to eq([30.0 + 40 + 5, 50.0 + 40 + 5])
    expect(totals[:b]).to eq([35.0 + 45 + 8, 33.0 + 45 + 8])
  end

  describe "interval" do
    it "defaults to the months both plans forecast" do
      comparison = described_class.new(plan_a, plan_b)

      expect([comparison.from, comparison.to]).to eq([start, Date.new(2025, 6, 1)])
      expect(comparison.interval_basis).to eq(:common)
      expect(comparison.interval_label).to eq("2025-01 – 2025-06")
    end

    it "falls back to plan A's forecast months when the plans have no common month" do
      later = create(:scenario, user: user, horizon: 3)
      product = create(:product, scenario: later, code: "A-1", values: Array.new(24, 10), start: Date.new(2024, 1, 1))
      add_result(finished_run(later), product, start: Date.new(2026, 1, 1), engine: Array.new(3, 12))

      comparison = described_class.new(plan_a, ScenarioPlan.new(later))

      expect([comparison.from, comparison.to, comparison.interval_basis]).to eq([start, Date.new(2025, 6, 1), :plan_a])
    end

    it "uses plan B's forecast months when plan A has no forecast, and A's next months when neither has one" do
      unforecast = create(:scenario, user: user, horizon: 3)
      create(:product, scenario: unforecast, code: "A-1", values: Array.new(6, 10), start: Date.new(2024, 7, 1))
      unforecast_plan = ScenarioPlan.new(unforecast)

      comparison = described_class.new(unforecast_plan, plan_b)
      expect([comparison.from, comparison.to, comparison.interval_basis]).to eq([start, Date.new(2025, 7, 1), :plan_b])

      comparison = described_class.new(unforecast_plan, ScenarioPlan.new(create(:scenario, user: user)))
      expect([comparison.from, comparison.to, comparison.interval_basis]).to eq([start, Date.new(2025, 3, 1), :no_forecast])
    end

    it "takes a user interval and swaps a reversed one" do
      comparison = described_class.new(plan_a, plan_b, from: Date.new(2025, 3, 15), to: start)

      expect([comparison.from, comparison.to, comparison.interval_basis]).to eq([start, Date.new(2025, 3, 1), :user])
    end
  end
end
