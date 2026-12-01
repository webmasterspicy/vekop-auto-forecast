# frozen_string_literal: true

require "json"
require "forecast_engine"
require_relative "support/series_helpers"

RSpec.describe ForecastEngine do
  include ForecastEngineSpecHelpers

  let(:profile) { ForecastEngineSpecHelpers::PROFILE }

  def methods_of(result)
    result.candidates.map { |c| c["method"] }
  end

  def eligible_methods_of(result)
    result.candidates.select { |c| c["eligible"] }.map { |c| c["method"] }
  end

  describe ".length_category" do
    it "follows the brief's length rules" do
      expect([0, 2, 3, 11, 12, 24, 25, 144].map { |n| described_class.length_category(n) })
        .to eq(%i[too_short too_short short short medium medium long long])
    end
  end

  describe "series shorter than 3 observations" do
    subject(:result) { described_class.forecast([10, 12], horizon: 6, seasonality: :seasonal) }

    it "requires manual planning" do
      expect(result.status).to eq(:manual_required)
      expect(result).to be_manual_required
      expect(result.length_category).to eq(:too_short)
      expect(result.method).to be_nil
      expect(result.method_label).to be_nil
      expect(result.params).to eq({})
      expect(result.accuracy).to be_nil
      expect(result.accuracy_metric).to be_nil
      expect(result.traffic_light).to be_nil
      expect(result.holdout).to be_nil
      expect(result.candidates).to eq([])
      expect(result.forecast).to eq([])
    end

    it "keeps the user's seasonality setting" do
      expect(result.seasonal).to be(true)
      expect(result.seasonality_source).to eq(:user)
    end

    it "also handles an empty series" do
      expect(described_class.forecast([]).status).to eq(:manual_required)
    end
  end

  describe "hold-out length" do
    it "is 3 below 12 points, 6 up to 24 and 12 above, keeping at least 2 training points" do
      lengths = [3, 4, 5, 11, 12, 24, 25, 60]
      holdouts = lengths.map { |n| described_class.forecast(trend_series(n, level: 50.0, slope: 1.0)).holdout }
      expect(holdouts).to eq([1, 2, 3, 3, 6, 6, 12, 12])
    end
  end

  describe "short series (3 <= n < 12)" do
    it "back-tests SES only below 6 observations, listing Holt as not eligible" do
      result = described_class.forecast(trend_series(5, level: 50.0, slope: 2.0, noise: 0.05))
      expect(result.length_category).to eq(:short)
      expect(methods_of(result)).to eq(%w[ses holt])
      expect(eligible_methods_of(result)).to eq(%w[ses])
      expect(candidate(result, "holt")["note"]).to include("6 or more observations")
      expect(result.method).to eq("ses")
    end

    it "lists Holt at n = 6 but cannot back-test it on a 3-point training window" do
      result = described_class.forecast(trend_series(6, level: 50.0, slope: 2.0))
      expect(candidate(result, "holt")["eligible"]).to be(false)
      expect(candidate(result, "holt")["note"]).to include("training window (3 of 6 points")
    end

    it "lets SES and Holt compete from n = 7" do
      result = described_class.forecast(trend_series(9, level: 50.0, slope: 4.0, noise: 0.01))
      expect(eligible_methods_of(result)).to eq(%w[ses holt])
      expect(result.method).to eq("holt")
    end
  end

  describe "medium series (12 <= n <= 24)" do
    it "lets SES, Holt and MA-trend compete" do
      result = described_class.forecast(trend_series(18, level: 100.0, slope: 3.0, noise: 0.03))
      expect(result.length_category).to eq(:medium)
      expect(eligible_methods_of(result)).to eq(%w[ses holt ma_trend])
      expect(result.seasonal).to be(false)
      expect(result.seasonality_source).to eq(:not_tested)
      expect(result.seasonality_test).to be_nil
    end

    it "adds MA-trend x user indices when the user marks the series seasonal" do
      values = seasonal_series(18, level: 200.0, slope: 2.0, noise: 0.02, start_month: 4)
      result = described_class.forecast(values, start_month: 4, seasonality: :seasonal, seasonal_indices: profile)
      expect(methods_of(result)).to eq(%w[ses holt ma_trend ma_trend_seasonal])
      expect(candidate(result, "ma_trend_seasonal")["note"]).to include("user-entered")
      expect(result.seasonal_indices).to eq(profile)
      expect(result.seasonal_indices_source).to eq(:user)
      expect(result.method).to eq("ma_trend_seasonal")
    end

    it "lists the seasonal candidate as not eligible when no indices are available" do
      result = described_class.forecast(seasonal_series(18, level: 200.0), seasonality: :seasonal)
      expect(result.seasonal).to be(true)
      expect(candidate(result, "ma_trend_seasonal")["eligible"]).to be(false)
      expect(candidate(result, "ma_trend_seasonal")["note"]).to include("No seasonal indices")
      expect(result.seasonal_indices).to be_nil
    end

    it "ignores user indices when the series is not treated as seasonal" do
      result = described_class.forecast(seasonal_series(18, level: 200.0), seasonal_indices: profile)
      expect(result.seasonal).to be(false)
      expect(methods_of(result)).not_to include("ma_trend_seasonal")
      expect(result.seasonal_indices).to be_nil
    end

    it "auto-detects seasonality at n = 24 and reuses the full-series indices in the back-test" do
      result = described_class.forecast(seasonal_series(24, level: 300.0, slope: 4.0, noise: 0.03))
      expect(result.seasonality_source).to eq(:auto_detected)
      expect(result.seasonal).to be(true)
      expect(result.seasonal_indices_source).to eq(:computed)
      expect(candidate(result, "ma_trend_seasonal")["eligible"]).to be(true)
      expect(candidate(result, "ma_trend_seasonal")["note"]).to include("reused")
    end
  end

  describe "long series (n > 24)" do
    let(:seasonal_values) { seasonal_series(60, level: 500.0, slope: 5.0, noise: 0.04, seed: 2) }

    it "uses decomposition, Holt-Winters, SES and Holt for a seasonal series" do
      result = described_class.forecast(seasonal_values)
      expect(result.length_category).to eq(:long)
      expect(result.seasonal).to be(true)
      expect(result.seasonality_source).to eq(:auto_detected)
      expect(eligible_methods_of(result)).to eq(%w[ses holt decomposition holt_winters])
      expect(candidate(result, "decomposition")["note"]).to include("training window")
      expect(result.seasonal_indices.size).to eq(12)
      expect(result.method).to satisfy { |m| %w[decomposition holt_winters].include?(m) }
    end

    it "uses MA-trend, SES and Holt for a non-seasonal series" do
      result = described_class.forecast(trend_series(40, level: 100.0, slope: 2.0, noise: 0.03))
      expect(result.seasonal).to be(false)
      expect(result.seasonality_source).to eq(:auto_detected)
      expect(methods_of(result)).to eq(%w[ses holt ma_trend])
      expect(result.seasonal_indices).to be_nil
    end

    it "marks Holt-Winters not eligible when the training window is shorter than 24 points" do
      result = described_class.forecast(seasonal_series(30, level: 500.0, slope: 5.0, noise: 0.02))
      expect(candidate(result, "holt_winters")["eligible"]).to be(false)
      expect(candidate(result, "holt_winters")["note"]).to include("24 points")
      expect(candidate(result, "decomposition")["eligible"]).to be(true)
      expect(candidate(result, "decomposition")["note"]).to include("reused")
    end

    it "marks decomposition not eligible when the training window gives fewer than two MA values" do
      result = described_class.forecast(seasonal_series(25, level: 500.0, noise: 0.02), seasonality: :seasonal)
      expect(candidate(result, "decomposition")["eligible"]).to be(false)
      expect(candidate(result, "decomposition")["note"]).to include("14 points")
    end

    it "marks Holt-Winters not eligible for non-positive values" do
      values = seasonal_series(48, level: 100.0, noise: 0.02).tap { |v| v[3] = 0.0 }
      result = described_class.forecast(values, seasonality: :seasonal)
      expect(candidate(result, "holt_winters")["eligible"]).to be(false)
      expect(candidate(result, "holt_winters")["note"]).to include("strictly positive")
    end

    it "lets the user's setting override the detection" do
      result = described_class.forecast(seasonal_values, seasonality: :non_seasonal)
      expect(result.seasonal).to be(false)
      expect(result.seasonality_source).to eq(:user)
      expect(result.seasonality_test["seasonal"]).to be(true) # still reported for information
      expect(methods_of(result)).to eq(%w[ses holt ma_trend])

      trend_only = described_class.forecast(trend_series(40, level: 100.0, slope: 2.0), seasonality: "seasonal")
      expect(trend_only.seasonal).to be(true)
      expect(methods_of(trend_only)).to include("decomposition", "holt_winters")
    end

    it "uses user indices instead of computed ones in the decomposition" do
      user = profile.reverse
      result = described_class.forecast(seasonal_values, seasonal_indices: user, horizon: 12)
      expect(result.seasonal_indices).to eq(user)
      expect(result.seasonal_indices_source).to eq(:user)
      expect(candidate(result, "decomposition")["note"]).to include("user-entered")
    end
  end

  describe "automatic selection" do
    let(:values) { seasonal_series(72, level: 400.0, slope: 3.0, noise: 0.05, seed: 8, start_month: 3) }
    subject(:result) { described_class.forecast(values, start_month: 3, horizon: 18) }

    it "selects the eligible candidate with the lowest hold-out score" do
      eligible = result.candidates.select { |c| c["eligible"] }
      best = eligible.min_by { |c| c["score"] }
      expect(result.candidates.count { |c| c["selected"] }).to eq(1)
      expect(result.selected_candidate).to eq(best)
      expect(result.method).to eq(best["method"])
      expect(result.method_label).to eq(best["label"])
      expect(result.accuracy).to eq(best["score"])
      expect(result.accuracy_metric).to eq("MAPE")
      expect(result.traffic_light).to eq(described_class.traffic_light(best["score"]))
    end

    it "scores each candidate on the last h points" do
      ses = candidate(result, "ses")
      model = ForecastEngine::Methods::SimpleExponentialSmoothing.fit(values.first(60))
      expected = ForecastEngine::Accuracy.mape(values.last(12), model.forecast(12))
      expect(ses["params"]).to eq(model.params)
      expect(ses["score"]).to be_within(1e-12).of(expected)
    end

    it "refits the winner on the full series and forecasts the horizon" do
      klass = ForecastEngine::Selector::METHODS.fetch(result.method)
      model = klass.fit(values, start_month: 3, seasonal_indices: result.seasonal_indices)
      expect(result.params).to eq(model.params)
      expect(result.forecast).to eq(model.forecast(18))
      expect(result.forecast.size).to eq(18)
    end

    it "falls back to the next-best candidate when the winner cannot be refitted" do
      first = described_class.forecast(values, start_month: 3)
      klass = ForecastEngine::Selector::METHODS.fetch(first.method)
      allow(klass).to receive(:fit).and_wrap_original do |original, series, **options|
        raise ForecastEngine::FitError, "test failure" if series.size == values.size

        original.call(series, **options)
      end

      second = described_class.forecast(values, start_month: 3)
      runner_up = first.candidates.select { |c| c["eligible"] && c["method"] != first.method }.min_by { |c| c["score"] }
      expect(second.method).to eq(runner_up["method"])
      expect(second.accuracy).to eq(runner_up["score"])
      expect(candidate(second, first.method)["note"]).to include("refit on the full series failed")
    end

    it "prefers the simpler method on a tie" do
      result = described_class.forecast(Array.new(15, 40.0))
      expect(candidate(result, "ses")["score"]).to eq(0.0)
      expect(candidate(result, "ma_trend")["score"]).to eq(0.0)
      expect(result.method).to eq("ses")
    end

    it "switches every score to sMAPE when the series contains a zero" do
      values = trend_series(20, level: 30.0, noise: 0.3, seed: 2).tap { |v| v[4] = 0.0 }
      result = described_class.forecast(values)
      expect(result.accuracy_metric).to eq("sMAPE")
      model = ForecastEngine::Methods::SimpleExponentialSmoothing.fit(values.first(14))
      expect(candidate(result, "ses")["score"])
        .to be_within(1e-12).of(ForecastEngine::Accuracy.smape(values.last(6), model.forecast(6)))
    end

    it "accepts negative values" do
      result = described_class.forecast(trend_series(30, level: -200.0, slope: 3.0, noise: 0.05))
      expect(result.status).to eq(:ok)
      expect(result.seasonal).to be(false)
      expect(result.seasonality_test["note"]).to start_with("Not tested")
    end
  end

  describe "forecast horizon" do
    it "returns one value per horizon month" do
      [1, 12, 24].each do |h|
        expect(described_class.forecast(seasonal_series(40, noise: 0.02), horizon: h).forecast.size).to eq(h)
      end
    end
  end

  describe "argument validation" do
    let(:values) { trend_series(12) }

    it "rejects a horizon outside 1..24" do
      [0, 25, 12.0, nil].each do |horizon|
        expect { described_class.forecast(values, horizon: horizon) }.to raise_error(ArgumentError, /horizon/)
      end
    end

    it "rejects a start month outside 1..12" do
      [0, 13, "1"].each do |month|
        expect { described_class.forecast(values, start_month: month) }.to raise_error(ArgumentError, /start_month/)
      end
    end

    it "rejects seasonal indices that are not 12 positive numbers" do
      [Array.new(11, 1.0), Array.new(11, 1.0) + [0.0], Array.new(11, 1.0) + [-1.0], Array.new(11, 1.0) + ["1"]]
        .each do |indices|
          expect { described_class.forecast(values, seasonal_indices: indices) }
            .to raise_error(ArgumentError, /seasonal_indices/)
        end
    end

    it "rejects an unknown seasonality setting" do
      expect { described_class.forecast(values, seasonality: :sometimes) }.to raise_error(ArgumentError, /seasonality/)
    end

    it "rejects values that are not finite numbers" do
      [[1, 2, nil], [1, 2, Float::NAN], [1, "2", 3], "1,2,3"].each do |bad|
        expect { described_class.forecast(bad) }.to raise_error(ArgumentError, /values/)
      end
    end
  end

  describe "Result#to_h" do
    it "is JSON-friendly" do
      result = described_class.forecast(seasonal_series(40, noise: 0.03), horizon: 6)
      hash = result.to_h
      expect(hash.keys).to include("status", "length_category", "method", "method_label", "params", "accuracy",
                                   "accuracy_metric", "traffic_light", "seasonal", "seasonality_source",
                                   "seasonality_test", "seasonal_indices", "holdout", "candidates", "forecast")
      expect(hash["status"]).to eq("ok")
      expect(hash["length_category"]).to eq("long")
      expect(hash["traffic_light"]).to be_a(String)
      expect(JSON.parse(JSON.generate(hash))).to eq(hash)
    end
  end

  it "runs a 144-point seasonal series in well under a second" do
    values = seasonal_series(144, level: 120.0, slope: 2.5, noise: 0.05, seed: 12)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = described_class.forecast(values, horizon: 24)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    expect(result.status).to eq(:ok)
    expect(elapsed).to be < 1.0
  end
end
