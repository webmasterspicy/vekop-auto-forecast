require "rails_helper"

RSpec.describe ForecastNarrative do
  let(:scenario) { create(:scenario, user: create(:user, :full), horizon: 6) }

  def narrative(product, result) = described_class.new(product, result, PlanCalculator.new(result), currency: "kHUF").sentences.join(" ")

  it "explains an automatic forecast with the year-on-year change" do
    # 2024-01 .. 2024-12 actuals; forecast 2025-01 .. 2025-06
    product = create(:product, scenario: scenario, values: Array.new(12, 100), start: Date.new(2024, 1, 1))
    result = add_result(finished_run(scenario), product, start: Date.new(2025, 1, 1), engine: Array.new(6, 110),
                                                         accuracy: 4.0)
    result.update!(method_source: "auto", holdout: 6, candidate_scores: [{ method: "ses", label: "SES", eligible: true, score: 4.0, selected: true }])
    text = narrative(product, result)

    expect(text).to include("the plan expects 660 kHUF, +10.0% compared with the same months a year earlier (600)")
    expect(text).to include("of the 1 methods tried")
    expect(text).to include("a good result")
  end

  it "mentions corrections and trend breaks" do
    product = create(:product, scenario: scenario, values: [100, 100, 100], start: Date.new(2024, 10, 1))
    result = add_result(finished_run(scenario), product, start: Date.new(2025, 1, 1), engine: Array.new(6, 100),
                                                         user_values: { 2 => 130.0 }, breaks: [2])

    expect(narrative(product, result)).to include("Your corrections change the plan by +120")
    expect(narrative(product, result)).to include("trend break from 2025-03")
  end

  it "explains manual planning for very short series" do
    product = create(:product, :too_short, scenario: scenario)
    result = add_result(finished_run(scenario), product, start: Date.new(2025, 1, 1), engine: Array.new(6, nil),
                                                         status: "manual_required")
    result.update!(observations_count: 2)

    expect(narrative(product, result)).to include("only 2 months of actuals")
    expect(narrative(product, result)).to include("No plan values have been entered yet.")
  end

  it "describes the seasonal peak and trough" do
    product = create(:product, :seasonal_36, scenario: scenario)
    result = run_forecast!(scenario).forecast_results.find_by!(product: product)

    expect(narrative(product, result)).to match(/Demand is seasonal \(detected from the data\): the strongest month is \w+/)
  end
end
