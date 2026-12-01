# frozen_string_literal: true

require "forecast_engine"
require_relative "support/series_helpers"

# Full-tier users can fix the method of a product or group ("basic parameters
# that influence the forecast"). The engine still back-tests every candidate.
RSpec.describe "ForecastEngine.forecast with a forced method" do
  include ForecastEngineSpecHelpers

  let(:seasonal) { seasonal_series(48, level: 200.0, slope: 1.5, noise: 0.03) }
  let(:trend) { trend_series(18, level: 100.0, slope: 2.0, noise: 0.02) }

  it "selects automatically when no method is given" do
    result = ForecastEngine.forecast(seasonal, horizon: 6)

    expect(result.method_source).to eq(:auto)
    expect(result.method_note).to be_nil
  end

  it "treats \"auto\" and an empty string like no method" do
    expect(ForecastEngine.forecast(trend, horizon: 3, method: "auto").method_source).to eq(:auto)
    expect(ForecastEngine.forecast(trend, horizon: 3, method: "").method_source).to eq(:auto)
  end

  it "uses an eligible forced method even if another one scores better" do
    auto = ForecastEngine.forecast(seasonal, horizon: 6)
    forced_key = (auto.candidates.select { |c| c["eligible"] }.map { |c| c["method"] } - [auto.method]).first
    result = ForecastEngine.forecast(seasonal, horizon: 6, method: forced_key)

    expect(result.method).to eq(forced_key)
    expect(result.method_source).to eq(:user)
    expect(result.method_note).to include("set by the user")
    expect(result.accuracy).to eq(candidate(result, forced_key)["score"])
    expect(result.candidates.map { |c| c["method"] }).to eq(auto.candidates.map { |c| c["method"] })
    expect(result.candidates.count { |c| c["selected"] }).to eq(1)
    expect(result.forecast.size).to eq(6)
  end

  it "falls back when the forced method is not used for the series length" do
    result = ForecastEngine.forecast(trend, horizon: 3, method: "holt_winters")

    expect(result.method_source).to eq(:fallback)
    expect(result.method_note).to include("only for seasonal series")
    expect(result.method).not_to eq("holt_winters")
  end

  it "falls back when the forced method is a candidate but cannot be back-tested" do
    short = trend_series(5, level: 50.0, slope: 1.0)
    result = ForecastEngine.forecast(short, horizon: 3, method: "holt")

    expect(result.method_source).to eq(:fallback)
    expect(result.method_note).to include("cannot be used")
    expect(result.method).to eq("ses")
  end

  it "rejects unknown method keys" do
    expect { ForecastEngine.forecast(trend, method: "arima") }.to raise_error(ArgumentError, /method must be/)
  end

  it "exposes the method keys and labels for the user interface" do
    expect(ForecastEngine.method_keys).to include("ses", "holt", "ma_trend", "decomposition", "holt_winters")
    expect(ForecastEngine.method_label("ses")).to eq("Simple exponential smoothing")
  end
end
