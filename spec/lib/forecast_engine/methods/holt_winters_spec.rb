# frozen_string_literal: true

require "forecast_engine"
require_relative "../support/series_helpers"

RSpec.describe ForecastEngine::Methods::HoltWinters do
  include ForecastEngineSpecHelpers

  let(:profile) { ForecastEngineSpecHelpers::PROFILE }

  describe "initial state and first steps (hand-calculated)" do
    # Year 1 = 100 * S, year 2 = 112 * S, S averages 1:
    #   level = 100, trend = (112 - 100) / 12 = 1, seasonals = S
    # alpha = beta = gamma = 0.5
    # t=0: base 101, forecast 101 * 0.8 = 80.8, y = 80
    #      level = 0.5*80/0.8 + 0.5*101 = 100.5, trend = 0.5*0.5 + 0.5*1 = 0.75
    #      new January factor = 0.5*80/101 + 0.5*0.8
    # t=1: base 101.25, forecast 101.25 * 0.85 = 86.0625, y = 85
    #      level = 0.5*85/0.85 + 0.5*101.25 = 100.625
    let(:values) { profile.map { |s| 100.0 * s } + profile.map { |s| 112.0 * s } }
    let(:model) { described_class.fit(values, alpha: 0.5, beta: 0.5, gamma: 0.5) }

    it "starts from the first-year mean, the year-on-year slope and the first-year ratios" do
      level, trend, seasonals = model.initial_state
      expect(level).to be_within(1e-12).of(100.0)
      expect(trend).to be_within(1e-12).of(1.0)
      expect(seasonals).to match(approximately(profile, 1e-12))
    end

    it "runs the recursion" do
      expect(model.fitted.first(2)).to match(approximately([80.8, 86.0625], 1e-9))
      single = described_class.new(values.first(2), 0.5, 0.5, 0.5, model.initial_state)
      expect(single.level).to be_within(1e-9).of(100.625)
      expect(single.next_seasonal_factors[10]).to be_within(1e-12).of((0.5 * 80 / 101) + 0.4)
    end
  end

  it "reproduces a stable seasonal pattern exactly" do
    values = seasonal_series(36, level: 100.0)
    model = described_class.fit(values)
    expect(model.sse).to be_within(1e-9).of(0.0)
    expect(model.forecast(14)).to match(approximately((36...50).map { |t| 100.0 * profile[t % 12] }))
  end

  it "picks the grid combination with the smallest in-sample SSE" do
    values = seasonal_series(48, level: 200.0, slope: 2.0, noise: 0.05, seed: 11)
    state = described_class.initial_state(values)
    grid = ForecastEngine::Grid::COARSE
    best = grid.product(grid, grid).min_by { |a, b, g| described_class.sse(values, a, b, g, state) }
    expect(described_class.fit(values).params.values).to eq(best)
  end

  it "uses the latest seasonal factor for every step, repeating every 12 months" do
    values = seasonal_series(48, level: 200.0, slope: 2.0, noise: 0.05, seed: 5)
    model = described_class.fit(values, alpha: 0.4, beta: 0.1, gamma: 0.7)
    factors = model.next_seasonal_factors
    expected = (1..24).map { |h| (model.level + (h * model.trend)) * factors[(h - 1) % 12] }
    expect(model.forecast(24)).to match(approximately(expected))
  end

  it "needs 24 strictly positive observations" do
    expect { described_class.fit(seasonal_series(23)) }.to raise_error(ArgumentError)
    expect { described_class.fit(seasonal_series(24).tap { |v| v[5] = 0.0 }) }.to raise_error(ArgumentError)
  end
end
