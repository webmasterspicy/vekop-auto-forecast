# frozen_string_literal: true

require "forecast_engine"
require_relative "../support/series_helpers"

RSpec.describe ForecastEngine::Methods::SimpleExponentialSmoothing do
  include ForecastEngineSpecHelpers

  describe "with a fixed alpha (hand-calculated)" do
    # y = 10 12 11 13, alpha = 0.5, level_0 = 10
    # t=1: forecast 10, error 2, level 11
    # t=2: forecast 11, error 0, level 11
    # t=3: forecast 11, error 2, level 12      SSE = 4 + 0 + 4 = 8
    subject(:model) { described_class.fit([10, 12, 11, 13], alpha: 0.5) }

    it "runs the recursion" do
      expect(model.fitted).to eq([10.0, 10.0, 11.0, 11.0])
      expect(model.sse).to eq(8.0)
      expect(model.level).to eq(12.0)
    end

    it "forecasts flat at the last level" do
      expect(model.forecast(3)).to eq([12.0, 12.0, 12.0])
    end

    it "reports alpha" do
      expect(model.params).to eq("alpha" => 0.5)
    end
  end

  describe "grid search" do
    it "picks the grid alpha with the smallest in-sample SSE" do
      values = trend_series(30, level: 50.0, slope: 0.5, noise: 0.1, seed: 7)
      best = ForecastEngine::Grid::FINE.min_by { |a| described_class.sse(values, a) }
      expect(described_class.fit(values).alpha).to eq(best)
    end

    it "follows a steady trend as closely as the grid allows" do
      expect(described_class.fit([1, 2, 3, 4, 5, 6]).alpha).to eq(0.95)
    end

    it "keeps the smallest alpha on ties" do
      expect(described_class.fit([5, 5, 5, 5]).alpha).to eq(0.05)
    end
  end

  it "needs at least two observations" do
    expect { described_class.fit([1]) }.to raise_error(ArgumentError)
  end
end
