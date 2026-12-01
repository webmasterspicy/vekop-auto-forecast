require "rails_helper"

RSpec.describe PlanEditor do
  let(:scenario) { create(:scenario, user: create(:user, :full)) }
  let(:product) { create(:product, scenario: scenario, values: [90, 95, 100], start: Date.new(2024, 10, 1)) }
  let(:run) { finished_run(scenario) }
  let(:user_values) { {} }
  let(:breaks) { [] }
  let(:seasonal_indices) { nil }
  # forecast 2025-01 .. 2025-06
  let(:result) do
    add_result(run, product, start: Date.new(2025, 1, 1), engine: [100, 110, 120, 130, 140, 150],
                             user_values: user_values, breaks: breaks, seasonal_indices: seasonal_indices)
  end

  def apply(**params)
    described_class.new(result).apply(params)
  end

  def user_values_now = result.forecast_values.reload.map { |v| v.user_value&.to_f }
  def breaks_now = result.forecast_values.reload.map(&:is_break)
  def plan_now = PlanCalculator.new(ForecastResult.find(result.id)).rows.map { |row| row.plan_value.round(4) }

  describe "set_value" do
    it "overrides one period and returns the result" do
      expect(apply(op: "set_value", period: "2025-02", value: "125,5")).to eq(result)

      expect(user_values_now).to eq([nil, 125.5, nil, nil, nil, nil])
      expect(plan_now).to eq([100, 125.5, 120, 130, 140, 150])
    end

    it "accepts a full date as the period" do
      apply(op: "set_value", period: "2025-03-01", value: 99)

      expect(user_values_now[2]).to eq(99.0)
    end

    it "clears the override when the value is blank" do
      apply(op: "set_value", period: "2025-02", value: "125")
      apply(op: "set_value", period: "2025-02", value: " ")

      expect(user_values_now).to all(be_nil)
      expect(plan_now).to eq([100, 110, 120, 130, 140, 150])
    end

    it "rejects periods outside the horizon and values that are not numbers" do
      expect { apply(op: "set_value", period: "2026-01", value: "1") }
        .to raise_error(PlanEditor::Error, "Period 2026-01 is not part of the forecast horizon")
      expect { apply(op: "set_value", period: "2025-01", value: "abc") }
        .to raise_error(PlanEditor::Error, "\"abc\" is not a number")
    end
  end

  describe "set_values" do
    it "overrides several periods at once" do
      apply(op: "set_values", values: [{ period: "2025-01", value: "101" }, { period: "2025-03", value: "121" }])

      expect(user_values_now).to eq([101.0, nil, 121.0, nil, nil, nil])
    end

    it "changes nothing when one of the periods is invalid" do
      expect do
        apply(op: "set_values", values: [{ period: "2025-01", value: "101" }, { period: "2030-01", value: "1" }])
      end.to raise_error(PlanEditor::Error)

      expect(user_values_now).to all(be_nil)
    end
  end

  describe "toggle_break" do
    it "marks and unmarks a trend break" do
      apply(op: "toggle_break", period: "2025-03")
      expect(breaks_now).to eq([false, false, true, false, false, false])

      apply(op: "toggle_break", period: "2025-03")
      expect(breaks_now).to all(be(false))
    end
  end

  describe "set_trend" do
    context "with a break at 2025-03 and no later break" do
      let(:breaks) { [2] }
      let(:user_values) { { 0 => 105, 4 => 999 } }

      it "makes the segment's end points the anchors and derives the values in between" do
        apply(op: "set_trend", period: "2025-03", start_value: "200", end_value: "260")

        expect(user_values_now).to eq([105.0, nil, 200.0, nil, nil, 260.0])
        expect(plan_now).to eq([105, 110, 200, 220, 240, 260])
      end
    end

    context "with a second break" do
      let(:breaks) { [2, 4] }

      it "ends the segment before the next break" do
        apply(op: "set_trend", period: "2025-03", start_value: 200, end_value: 260)

        expect(user_values_now).to eq([nil, nil, 200.0, 260.0, nil, nil])
        expect(plan_now.first(4)).to eq([100, 110, 200, 260])
      end
    end

    context "with seasonal indices" do
      let(:breaks) { [2] }
      let(:seasonal_indices) { Array.new(12) { |i| i == 2 ? 1.5 : 1.0 } } # March 1.5

      it "re-seasonalises the trend values at the anchors" do
        apply(op: "set_trend", period: "2025-03", start_value: 200, end_value: 260)

        expect(user_values_now).to eq([nil, nil, 300.0, nil, nil, 260.0])
        expect(plan_now).to eq([100, 110, 300, 220, 240, 260])
      end
    end

    it "creates the trend break when the line is set where there is none (setting the trend line directly)" do
      apply(op: "set_trend", period: "2025-03", start_value: 1, end_value: 2)

      expect(result.forecast_values.reload.map(&:is_break)).to eq([false, false, true, false, false, false])
      expect(user_values_now).to eq([nil, nil, 1.0, nil, nil, 2.0])
    end

    it "does not leave a break behind when the line is incomplete" do
      expect { apply(op: "set_trend", period: "2025-03", start_value: 1, end_value: "") }
        .to raise_error(PlanEditor::Error, "Both ends of the trend line are needed")
      expect(result.forecast_values.reload.map(&:is_break)).to all(be(false))
    end

    context "with a break" do
      let(:breaks) { [2] }

      it "needs both ends of the line" do
        expect { apply(op: "set_trend", period: "2025-03", start_value: 1, end_value: "") }
          .to raise_error(PlanEditor::Error, "Both ends of the trend line are needed")
      end
    end
  end

  describe "reset" do
    let(:user_values) { { 0 => 1, 3 => 2 } }
    let(:breaks) { [1, 4] }

    it "removes every override and break" do
      apply(op: "reset")

      expect(user_values_now).to all(be_nil)
      expect(breaks_now).to all(be(false))
      expect(plan_now).to eq([100, 110, 120, 130, 140, 150])
    end
  end

  it "raises for an unknown operation" do
    expect { apply(op: "explode") }.to raise_error(PlanEditor::Error, "Unknown operation \"explode\"")
  end
end
