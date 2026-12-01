# frozen_string_literal: true

require "json"
require "forecast_engine"
require_relative "support/series_helpers"

# Reference check against Python statsmodels (brief 6.7). The fixture is
# produced by script/reference/generate_reference.py; see
# docs/forecast_engine.md for how to regenerate it.
RSpec.describe "Reference check against statsmodels" do
  include ForecastEngineSpecHelpers

  # Agreement is required to a relative difference of 1e-9.
  reference = JSON.parse(File.read(File.expand_path("../../fixtures/forecast_engine/reference.json", __dir__)))
  series = reference["series"].transform_values { |s| s["values"] }
  horizon = reference["horizon"]

  def close_to(values, relative: 1e-9)
    Array(values).map { |v| v.nil? ? nil : a_value_within(relative * [v.abs, 1.0].max).of(v) }
  end

  it "uses the real AirPassengers series" do
    expect(series["air_passengers"].size).to eq(144)
    expect(reference["series"]["air_passengers"]["first_period"]).to eq("1949-01")
  end

  reference["ses"].each do |ref|
    it "agrees on SES for #{ref['series']} with alpha #{ref['alpha']}" do
      model = ForecastEngine::Methods::SimpleExponentialSmoothing.fit(series[ref["series"]], alpha: ref["alpha"])
      expect(model.fitted).to match(close_to(ref["fitted"]))
      expect(model.sse).to match(close_to(ref["sse"]).first)
      expect(model.level).to match(close_to(ref["final_level"]).first)
      expect(model.forecast(horizon)).to match(close_to(ref["forecast"]))
    end
  end

  reference["holt"].each do |ref|
    it "agrees on Holt for #{ref['series']} with alpha #{ref['alpha']}, beta #{ref['beta']}" do
      model = ForecastEngine::Methods::Holt.fit(series[ref["series"]], alpha: ref["alpha"], beta: ref["beta"])
      expect(model.fitted).to match(close_to(ref["fitted"]))
      expect(model.sse).to match(close_to(ref["sse"]).first)
      expect([model.level, model.trend]).to match(close_to([ref["final_level"], ref["final_trend"]]))
      expect(model.forecast(horizon)).to match(close_to(ref["forecast"]))
    end
  end

  reference["holt_winters"].each do |ref|
    describe "Holt-Winters for #{ref['series']} with #{ref.values_at('alpha', 'beta', 'gamma').join(', ')}" do
      let(:model) do
        ForecastEngine::Methods::HoltWinters.fit(series[ref["series"]], alpha: ref["alpha"], beta: ref["beta"],
                                                                         gamma: ref["gamma"])
      end

      it "agrees on the initial state, fitted values, SSE and final states" do
        level, trend, seasonals = model.initial_state
        expect([level, trend, *seasonals])
          .to match(close_to([ref["initial_level"], ref["initial_trend"], *ref["initial_seasonal"]]))
        expect(model.fitted).to match(close_to(ref["fitted"]))
        expect(model.sse).to match(close_to(ref["sse"]).first)
        expect([model.level, model.trend, *model.next_seasonal_factors])
          .to match(close_to([ref["final_level"], ref["final_trend"], *ref["next_seasonal_factors"]]))
      end

      it "agrees on the forecast built from statsmodels' final states" do
        expect(model.forecast(horizon)).to match(close_to(ref["forecast"]))
      end

      it "agrees with statsmodels' forecast() except at steps 12 and 24" do
        # statsmodels reuses the previous cycle's seasonal factor at multiples of 12;
        # see script/reference/generate_reference.py.
        steps = (0...horizon).reject { |i| ((i + 1) % 12).zero? }
        expect(model.forecast(horizon).values_at(*steps)).to match(close_to(ref["statsmodels_forecast"].values_at(*steps)))
      end
    end
  end

  reference["decomposition"].each do |ref|
    it "agrees on the 2x12 MA trend and seasonal indices of seasonal_decompose for #{ref['series']}" do
      values = series[ref["series"]]
      expect(ForecastEngine::Stats.centred_moving_average2x12(values)).to match(close_to(ref["trend"]))
      expect(ForecastEngine::Seasonality.indices(values, 1)).to match(close_to(ref["seasonal_indices"]))
    end
  end

  {
    "ses" => ForecastEngine::Methods::SimpleExponentialSmoothing,
    "holt" => ForecastEngine::Methods::Holt,
    "holt_winters" => ForecastEngine::Methods::HoltWinters
  }.each do |kind, klass|
    reference["grid_search"][kind].each do |ref|
      it "picks the same #{kind} grid parameters as a statsmodels SSE search on #{ref['series']}" do
        model = klass.fit(series[ref["series"]])
        expect(model.params).to eq(ref.slice("alpha", "beta", "gamma"))
        expect(model.sse).to match(close_to(ref["sse"]).first)
      end
    end
  end
end
