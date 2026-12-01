# frozen_string_literal: true

require "forecast_engine"
require_relative "../support/series_helpers"

RSpec.describe ForecastEngine::Methods::Decomposition do
  include ForecastEngineSpecHelpers

  let(:profile) { ForecastEngineSpecHelpers::PROFILE }
  # y_t = (200 + 3t) * S(month): deseasonalised it is exactly 200 + 3t, and a
  # centred 2x12 MA of a straight line is the line itself.
  let(:values) { seasonal_series(36, level: 200.0, slope: 3.0) }

  it "recovers the trend line from the 2x12 MA of the deseasonalised series" do
    model = described_class.fit(values, start_month: 1, seasonal_indices: profile)
    expect(model.intercept).to be_within(1e-9).of(200.0)
    expect(model.slope).to be_within(1e-9).of(3.0)
    expect(model.trend.compact.size).to eq(36 - 12)
  end

  it "multiplies the extrapolated trend by the seasonal index of each month" do
    model = described_class.fit(values, start_month: 1, seasonal_indices: profile)
    expected = (36...48).map { |t| (200.0 + (3.0 * t)) * profile[t % 12] }
    expect(model.forecast(12)).to match(approximately(expected))
  end

  it "keeps the forecast level when the indices do not average 1" do
    scaled = profile.map { |s| s * 2.0 }
    plain = described_class.fit(values, start_month: 1, seasonal_indices: profile)
    doubled = described_class.fit(values, start_month: 1, seasonal_indices: scaled)
    expect(doubled.forecast(12)).to match(approximately(plain.forecast(12)))
  end

  it "aligns the indices with calendar months" do
    shifted = seasonal_series(36, level: 200.0, slope: 3.0, start_month: 7)
    model = described_class.fit(shifted, start_month: 7, seasonal_indices: profile)
    expect(model.forecast(1).first).to be_within(1e-9).of((200.0 + (3.0 * 36)) * profile[(6 + 36) % 12])
  end

  it "needs 14 observations and seasonal indices" do
    expect { described_class.fit(values.first(13), start_month: 1, seasonal_indices: profile) }
      .to raise_error(ArgumentError)
    expect { described_class.fit(values, start_month: 1, seasonal_indices: nil) }.to raise_error(ArgumentError)
  end
end
