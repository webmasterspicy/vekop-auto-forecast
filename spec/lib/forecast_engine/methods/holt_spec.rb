# frozen_string_literal: true

require "forecast_engine"
require_relative "../support/series_helpers"

RSpec.describe ForecastEngine::Methods::Holt do
  include ForecastEngineSpecHelpers

  describe "with fixed alpha and beta (hand-calculated)" do
    # y = 10 12 15 16, alpha = beta = 0.5, level_0 = 10, trend_0 = 12 - 10 = 2
    # t=1: forecast 12,    error 0,     level 12,     trend 0.5*2 + 0.5*2 = 2
    # t=2: forecast 14,    error 1,     level 14.5,   trend 0.5*2.5 + 0.5*2 = 2.25
    # t=3: forecast 16.75, error -0.75, level 16.375, trend 0.5*1.875 + 0.5*2.25 = 2.0625
    # SSE = 1 + 0.5625 = 1.5625
    subject(:model) { described_class.fit([10, 12, 15, 16], alpha: 0.5, beta: 0.5) }

    it "runs the recursion" do
      expect(model.fitted).to eq([10.0, 12.0, 14.0, 16.75])
      expect(model.sse).to eq(1.5625)
      expect(model.level).to eq(16.375)
      expect(model.trend).to eq(2.0625)
    end

    it "extrapolates the last level and trend" do
      expect(model.forecast(2)).to eq([18.4375, 20.5])
    end

    it "reports alpha and beta" do
      expect(model.params).to eq("alpha" => 0.5, "beta" => 0.5)
    end
  end

  describe "grid search" do
    it "picks the grid pair with the smallest in-sample SSE" do
      values = trend_series(30, level: 50.0, slope: 1.5, noise: 0.1, seed: 3)
      pairs = ForecastEngine::Grid::FINE.product(ForecastEngine::Grid::FINE)
      best = pairs.min_by { |a, b| described_class.sse(values, a, b) }
      model = described_class.fit(values)
      expect([model.alpha, model.beta]).to eq(best)
    end

    it "continues an exact line" do
      model = described_class.fit((0...8).map { |t| 5.0 + (3.0 * t) })
      expect(model.sse).to be < 1e-20
      expect(model.forecast(2)).to match(approximately([29.0, 32.0]))
    end
  end

  it "needs at least four observations" do
    expect { described_class.fit([1, 2, 3]) }.to raise_error(ArgumentError)
  end
end
