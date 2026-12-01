# frozen_string_literal: true

require "forecast_engine"
require_relative "../support/series_helpers"

RSpec.describe ForecastEngine::Methods::MaTrend do
  include ForecastEngineSpecHelpers

  # y = 1 3 2 4 3 5 -> 3-point MA at t = 1..4: 2 3 3 4
  # OLS: mean t 2.5, mean MA 3, Sxy = 3, Sxx = 5 -> slope 0.6, intercept 1.5
  # forecast t = 6, 7: 1.5 + 0.6*6 = 5.1, 1.5 + 0.6*7 = 5.7
  subject(:model) { described_class.fit([1, 3, 2, 4, 3, 5]) }

  it "fits a least-squares line through the centred 3-point MA" do
    expect(model.moving_average).to eq([nil, 2.0, 3.0, 3.0, 4.0, nil])
    expect(model.intercept).to be_within(1e-12).of(1.5)
    expect(model.slope).to be_within(1e-12).of(0.6)
  end

  it "extrapolates the line" do
    expect(model.forecast(2)).to match(approximately([5.1, 5.7]))
  end

  it "reports the line" do
    expect(model.params.keys).to eq(%w[intercept slope moving_average])
  end

  it "needs at least four observations" do
    expect { described_class.fit([1, 2, 3]) }.to raise_error(ArgumentError)
  end
end

RSpec.describe ForecastEngine::Methods::SeasonalMaTrend do
  include ForecastEngineSpecHelpers

  # Indices: January 0.8, February 1.2, other months 1.0. Series starts in January:
  # y = (10 + t) * S  -> 8, 13.2, 12, 13, 14, 15; deseasonalised 10 .. 15
  # MA = 11 12 13 14 at t = 1..4 -> line 10 + t
  # forecast t = 6..13 (Jul .. Feb): 16 17 18 19 20 21, 22*0.8 = 17.6, 23*1.2 = 27.6
  let(:indices) { [0.8, 1.2] + Array.new(10, 1.0) }

  it "deseasonalises, fits the MA line and reseasonalises the forecast" do
    model = described_class.fit([8, 13.2, 12, 13, 14, 15], start_month: 1, seasonal_indices: indices)
    expect(model.intercept).to be_within(1e-12).of(10.0)
    expect(model.slope).to be_within(1e-12).of(1.0)
    expect(model.forecast(8)).to match(approximately([16, 17, 18, 19, 20, 21, 17.6, 27.6]))
  end

  it "uses the calendar month of each position" do
    values = seasonal_series(15, level: 100.0, start_month: 10)
    model = described_class.fit(values, start_month: 10, seasonal_indices: ForecastEngineSpecHelpers::PROFILE)
    expected = (15...21).map { |t| 100.0 * ForecastEngineSpecHelpers::PROFILE[(9 + t) % 12] }
    expect(model.forecast(6)).to match(approximately(expected))
  end

  it "needs seasonal indices" do
    expect { described_class.fit([1, 2, 3, 4], start_month: 1, seasonal_indices: nil) }.to raise_error(ArgumentError)
  end
end
