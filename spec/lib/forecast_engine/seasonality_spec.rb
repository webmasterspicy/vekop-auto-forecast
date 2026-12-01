# frozen_string_literal: true

require "forecast_engine"
require_relative "support/series_helpers"

RSpec.describe ForecastEngine::Seasonality do
  include ForecastEngineSpecHelpers

  let(:profile) { ForecastEngineSpecHelpers::PROFILE }

  describe ".indices" do
    it "recovers a stable multiplicative pattern (actual / 2x12 MA per calendar month)" do
      expect(described_class.indices(seasonal_series(36, level: 100.0), 1)).to match(approximately(profile, 1e-12))
    end

    it "returns January-first indices whatever month the series starts in" do
      values = seasonal_series(30, level: 100.0, start_month: 5)
      expect(described_class.indices(values, 5)).to match(approximately(profile, 1e-12))
    end

    it "matches a hand-calculated case at n = 24" do
      # Constant level 10 with every July doubled (start January): each 2x12 MA
      # covers exactly one July (or two half-weighted ones) -> MA = 130/12.
      values = Array.new(24) { |t| t % 12 == 6 ? 20.0 : 10.0 }
      ratio_other = 10.0 / (130.0 / 12)
      ratio_july = 20.0 / (130.0 / 12)
      mean = ((11 * ratio_other) + ratio_july) / 12
      expected = Array.new(12) { |m| (m == 6 ? ratio_july : ratio_other) / mean }
      expect(described_class.indices(values, 1)).to match(approximately(expected, 1e-12))
    end

    it "normalises the indices to an average of 1" do
      values = seasonal_series(60, level: 300.0, slope: 4.0, noise: 0.1, seed: 9)
      expect(described_class.indices(values, 3).sum / 12).to be_within(1e-12).of(1.0)
    end

    it "needs 24 observations and a positive moving average" do
      expect(described_class.indices(seasonal_series(23), 1)).to be_nil
      expect(described_class.indices(Array.new(30, -5.0), 1)).to be_nil
    end
  end

  describe ".detect" do
    it "flags a strongly seasonal series" do
      detection = described_class.detect(seasonal_series(48, level: 200.0, slope: 2.0, noise: 0.03), 1)
      expect(detection.seasonal).to be(true)
      expect(detection.acf12).to be > 0.3
      expect(detection.index_spread).to be > 0.05
      expect(detection.indices.size).to eq(12)
    end

    it "works from 24 observations" do
      expect(described_class.detect(seasonal_series(24, level: 200.0, slope: 2.0, noise: 0.03), 1).seasonal).to be(true)
    end

    it "measures the lag-12 autocorrelation of the series divided by its OLS trend" do
      values = seasonal_series(40, level: 150.0, slope: 1.0, noise: 0.05, seed: 4)
      t = (0...40).to_a
      intercept, slope = ForecastEngine::Stats.linear_regression(t, values)
      ratios = values.each_with_index.map { |v, i| v / (intercept + (slope * i)) }
      expect(described_class.detect(values, 1).acf12)
        .to be_within(1e-12).of(ForecastEngine::Stats.autocorrelation(ratios, 12))
    end

    it "does not flag a trend without seasonality" do
      detection = described_class.detect(trend_series(48, level: 200.0, slope: 2.0, noise: 0.05), 1)
      expect(detection.seasonal).to be(false)
    end

    it "requires the indices to vary by more than 5 %" do
      small = profile.map { |s| 1.0 + ((s - 1.0) * 0.1) } # +/-2.5 %
      detection = described_class.detect(seasonal_series(48, level: 200.0, profile: small, noise: 0.002), 1)
      expect(detection.acf12).to be > 0.3
      expect(detection.index_spread).to be < 0.05
      expect(detection.seasonal).to be(false)
      expect(detection.note).to include("5%")
    end

    it "requires the lag-12 autocorrelation to exceed 0.3" do
      detection = described_class.detect(trend_series(36, level: 100.0, noise: 0.4, seed: 3), 1)
      expect(detection.index_spread).to be > 0.05
      expect(detection.acf12).to be <= 0.3
      expect(detection.seasonal).to be(false)
      expect(detection.note).to include("autocorrelation")
    end

    it "does not test a series whose trend is not positive" do
      detection = described_class.detect(trend_series(30, level: -50.0, slope: 1.0), 1)
      expect(detection.seasonal).to be(false)
      expect(detection.acf12).to be_nil
      expect(detection.note).to start_with("Not tested")
    end

    it "refuses series shorter than 24 observations" do
      expect { described_class.detect(seasonal_series(23), 1) }.to raise_error(ArgumentError)
    end

    it "exports its statistics with String keys" do
      hash = described_class.detect(seasonal_series(36, level: 100.0, noise: 0.02), 1).to_h
      expect(hash.keys).to include("seasonal", "acf12", "index_spread", "index_min", "index_max", "note")
    end
  end
end
