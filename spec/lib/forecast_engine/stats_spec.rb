# frozen_string_literal: true

require "forecast_engine"
require_relative "support/series_helpers"

RSpec.describe ForecastEngine::Stats do
  include ForecastEngineSpecHelpers

  describe ".mean" do
    it "averages the values" do
      expect(described_class.mean([1, 2, 3, 6])).to eq(3.0)
    end

    it "rejects an empty list" do
      expect { described_class.mean([]) }.to raise_error(ArgumentError)
    end
  end

  describe ".linear_regression" do
    it "recovers an exact line" do
      expect(described_class.linear_regression([0, 1, 2, 3], [1, 3, 5, 7])).to match(approximately([1.0, 2.0]))
    end

    it "matches a hand-calculated least-squares fit" do
      # mean x = 2.5, mean y = 4, Sxy = 7, Sxx = 5 -> slope 1.4, intercept 4 - 1.4 * 2.5 = 0.5
      expect(described_class.linear_regression([1, 2, 3, 4], [2, 3, 5, 6])).to match(approximately([0.5, 1.4]))
    end

    it "returns a flat line when x does not vary" do
      expect(described_class.linear_regression([2, 2], [1, 3])).to eq([2.0, 0.0])
    end

    it "needs at least two points" do
      expect { described_class.linear_regression([1], [1]) }.to raise_error(ArgumentError)
    end
  end

  describe ".centred_moving_average3" do
    it "averages each point with its neighbours" do
      expect(described_class.centred_moving_average3([1, 3, 2, 4, 3, 5])).to eq([nil, 2.0, 3.0, 3.0, 4.0, nil])
    end
  end

  describe ".centred_moving_average2x12" do
    it "uses half weights on the outer months" do
      values = (1..13).to_a
      # (0.5*1 + 2 + ... + 12 + 0.5*13) / 12 = (7 + 77) / 12 = 7
      expect(described_class.centred_moving_average2x12(values)).to eq([nil] * 6 + [7.0] + [nil] * 6)
    end

    it "keeps a linear trend and removes a stable seasonal pattern" do
      values = seasonal_series(36, level: 100.0)
      ma = described_class.centred_moving_average2x12(values)
      expect(ma.first(6)).to all(be_nil)
      expect(ma.last(6)).to all(be_nil)
      expect(ma.compact).to all(be_within(1e-9).of(100.0))

      linear = (0...30).map { |t| 5.0 + (2.0 * t) }
      expect(described_class.centred_moving_average2x12(linear).compact)
        .to match(approximately((6..23).map { |t| 5.0 + (2.0 * t) }))
    end
  end

  describe ".line_through" do
    it "fits the non-nil points of a sparse series" do
      expect(described_class.line_through([nil, 2.0, 3.0, 3.0, 4.0, nil])).to match(approximately([1.5, 0.6]))
    end

    it "returns nil with fewer than two points" do
      expect(described_class.line_through([nil, 2.0, nil])).to be_nil
    end
  end

  describe ".autocorrelation" do
    it "matches hand-calculated values" do
      # deviations -2 -1 0 1 2, variance sum 10
      # lag 1: (-1)(-2) + 0(-1) + 1*0 + 2*1 = 4  -> 0.4
      # lag 2: 0(-2) + 1(-1) + 2*0 = -1         -> -0.1
      expect(described_class.autocorrelation([1, 2, 3, 4, 5], 1)).to be_within(1e-12).of(0.4)
      expect(described_class.autocorrelation([1, 2, 3, 4, 5], 2)).to be_within(1e-12).of(-0.1)
    end

    it "is 0 for a constant series" do
      expect(described_class.autocorrelation([3, 3, 3, 3], 1)).to eq(0.0)
    end

    it "rejects a lag that is not shorter than the series" do
      expect { described_class.autocorrelation([1, 2, 3], 3) }.to raise_error(ArgumentError)
    end
  end

  describe ".month_index" do
    it "maps positions to calendar months, January = 0" do
      expect(described_class.month_index(11, 0)).to eq(10)
      expect(described_class.month_index(11, 2)).to eq(0)
      expect(described_class.month_index(1, 25)).to eq(1)
    end
  end
end

RSpec.describe ForecastEngine::Grid do
  it "has the 0.05-step grid from 0.05 to 0.95" do
    expect(described_class::FINE.size).to eq(19)
    expect(described_class::FINE.first).to eq(0.05)
    expect(described_class::FINE.last).to eq(0.95)
    expect(described_class::FINE).to include(0.15, 0.35, 0.7)
  end

  it "has the 0.1-step grid from 0.1 to 0.9" do
    expect(described_class::COARSE).to eq([0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9])
  end
end
