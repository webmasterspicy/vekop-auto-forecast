# frozen_string_literal: true

require "forecast_engine"
require_relative "support/series_helpers"

RSpec.describe ForecastEngine::Adjustment do
  include ForecastEngineSpecHelpers

  def apply(**options)
    described_class.apply(start_month: 1, **options)
  end

  describe "value overrides without breaks" do
    it "replaces the forecast in the overridden periods only" do
      result = apply(base: [10.0, 11.0, 12.0], overrides: { 1 => 50.0 })
      expect(result[:values]).to eq([10.0, 50.0, 12.0])
      expect(result[:segments]).to eq([])
    end

    it "keeps nil where there is neither a forecast nor an override" do
      result = apply(base: [nil, nil, nil], overrides: { 2 => 7 })
      expect(result[:values]).to eq([nil, nil, 7.0])
    end

    it "accepts index keys as strings (JSON) and ignores nil overrides" do
      result = apply(base: [1.0, 2.0, 3.0], overrides: { "0" => 9, 2 => nil })
      expect(result[:values]).to eq([9.0, 2.0, 3.0])
    end
  end

  describe "a trend break with two or more anchors" do
    # Anchors (2, 20) and (4, 22): line 18 + 1*i
    subject(:result) do
      apply(base: [10.0, 11.0, 12.0, 13.0, 14.0, 15.0], overrides: { 2 => 20.0, 4 => 22.0 }, breaks: [2])
    end

    it "keeps the forecast before the break and fits a line through the anchors from the break on" do
      expect(result[:values]).to match(approximately([10.0, 11.0, 20.0, 21.0, 22.0, 23.0]))
    end

    it "describes the segment" do
      segment = result[:segments].first
      expect(segment).to include("from" => 2, "to" => 5, "anchors" => [2, 4], "basis" => "anchors")
      expect(segment["intercept"]).to be_within(1e-12).of(18.0)
      expect(segment["slope"]).to be_within(1e-12).of(1.0)
    end

    it "uses least squares for more than two anchors and keeps the user's values at the anchors" do
      # anchors (1, 10), (2, 14), (3, 12): mean i 2, mean v 12, Sxy = 2, Sxx = 2 -> slope 1, intercept 10
      result = apply(base: [5.0, 5.0, 5.0, 5.0, 5.0], overrides: { 1 => 10.0, 2 => 14.0, 3 => 12.0 }, breaks: [1])
      expect(result[:values]).to match(approximately([5.0, 10.0, 14.0, 12.0, 14.0]))
      expect(result[:segments].first["intercept"]).to be_within(1e-12).of(10.0)
      expect(result[:segments].first["slope"]).to be_within(1e-12).of(1.0)
    end
  end

  describe "seasonal indices" do
    # April (index 3) has index 2.0, every other month 1.0. Anchors (2, 20) and
    # (3, 42) deseasonalise to (2, 20) and (3, 21): line 18 + 1*i; index 4 (May) = 22.
    let(:indices) { [1.0, 1.0, 1.0, 2.0] + Array.new(8, 1.0) }

    it "deseasonalises the anchors and reseasonalises the line" do
      result = apply(base: Array.new(6, 10.0), overrides: { 2 => 20.0, 3 => 42.0 }, breaks: [2],
                     seasonal_indices: indices)
      expect(result[:values]).to match(approximately([10.0, 10.0, 20.0, 42.0, 22.0, 23.0]))
      expect(result[:segments].first["slope"]).to be_within(1e-12).of(1.0)
    end

    it "applies the index of each period's calendar month" do
      # start in March: index 1 is April (2.0). One anchor at index 0 (March) = 30,
      # base deseasonalised is flat -> slope 0 -> April = 30 * 2.0
      result = described_class.apply(base: [10.0, 20.0, 10.0], start_month: 3, overrides: { 0 => 30.0 }, breaks: [0],
                                     seasonal_indices: indices)
      expect(result[:values]).to match(approximately([30.0, 60.0, 30.0]))
    end
  end

  describe "a trend break with exactly one anchor" do
    it "draws the line through the anchor with the slope of the forecast" do
      result = apply(base: [100.0, 102.0, 104.0, 106.0, 108.0, 110.0], overrides: { 3 => 120.0 }, breaks: [3])
      expect(result[:values]).to match(approximately([100.0, 102.0, 104.0, 120.0, 122.0, 124.0]))
      segment = result[:segments].first
      expect(segment["basis"]).to eq("anchor_with_base_slope")
      expect(segment["slope"]).to be_within(1e-12).of(2.0)
      expect(segment["intercept"]).to be_within(1e-12).of(114.0)
    end

    it "uses a flat line when there is no forecast to take the slope from" do
      result = apply(base: [nil, nil, nil, nil], overrides: { 1 => 40.0 }, breaks: [1])
      expect(result[:values]).to eq([nil, 40.0, 40.0, 40.0])
      expect(result[:segments].first["slope"]).to eq(0.0)
    end

    it "lets the anchor sit anywhere in the segment" do
      result = apply(base: [10.0, 10.0, 11.0, 12.0, 13.0], overrides: { 4 => 20.0 }, breaks: [2])
      expect(result[:values]).to match(approximately([10.0, 10.0, 18.0, 19.0, 20.0]))
    end
  end

  describe "a trend break without anchors" do
    it "keeps the forecast and reports its fitted line for drawing" do
      result = apply(base: [1.0, 2.0, 4.0, 6.0, 8.0], breaks: [2])
      expect(result[:values]).to eq([1.0, 2.0, 4.0, 6.0, 8.0])
      segment = result[:segments].first
      expect(segment["basis"]).to eq("base")
      expect(segment["anchors"]).to eq([])
      expect(segment["slope"]).to be_within(1e-12).of(2.0)
      expect(segment["intercept"]).to be_within(1e-12).of(0.0)
    end

    it "has no line when there is no forecast" do
      result = apply(base: [nil, nil, nil], breaks: [1])
      expect(result[:values]).to eq([nil, nil, nil])
      expect(result[:segments].first).to include("intercept" => nil, "slope" => nil)
    end
  end

  describe "several breaks" do
    subject(:result) do
      apply(base: [10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0], overrides: { 0 => 1.0, 2 => 20.0, 3 => 22.0, 5 => 50.0 },
            breaks: [4, 2, 4])
    end

    it "splits the horizon into segments that end before the next break" do
      expect(result[:segments].map { |s| [s["from"], s["to"]] }).to eq([[2, 3], [4, 6]])
    end

    it "fits each segment on its own anchors" do
      # before the first break: plain override at 0
      # segment 2..3: anchors (2, 20), (3, 22) -> line 16 + 2i
      # segment 4..6: anchor (5, 50) with the base slope 0 -> flat 50
      expect(result[:values]).to match(approximately([1.0, 10.0, 20.0, 22.0, 50.0, 50.0, 50.0]))
    end
  end

  describe "argument validation" do
    it "rejects indexes outside the horizon" do
      expect { apply(base: [1.0, 2.0], overrides: { 2 => 1.0 }) }.to raise_error(ArgumentError, /outside/)
      expect { apply(base: [1.0, 2.0], breaks: [-1]) }.to raise_error(ArgumentError, /outside/)
      expect { apply(base: [1.0, 2.0], overrides: { "x" => 1.0 }) }.to raise_error(ArgumentError, /not an index/)
    end

    it "rejects bad seasonal indices, start month and values" do
      expect { apply(base: [1.0], seasonal_indices: [1.0]) }.to raise_error(ArgumentError, /seasonal_indices/)
      expect { described_class.apply(base: [1.0], start_month: 0) }.to raise_error(ArgumentError, /start_month/)
      expect { apply(base: [1.0], overrides: { 0 => "a" }) }.to raise_error(ArgumentError)
      expect { apply(base: "1.0") }.to raise_error(ArgumentError, /base/)
    end
  end
end
