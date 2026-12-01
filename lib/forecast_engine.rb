# frozen_string_literal: true

# VEKOP Auto-Forecast engine (developer brief, section 6).
#
# Plain Ruby, standard library only. The Rails app calls:
#
#   result = ForecastEngine.forecast(values, start_month: 1, horizon: 12,
#                                    seasonality: :auto, seasonal_indices: nil)
#   ForecastEngine.traffic_light(score)
#   ForecastEngine::Adjustment.apply(base:, start_month:, overrides:, breaks:, seasonal_indices:)
#
# See docs/forecast_engine.md for the method descriptions and test report.
module ForecastEngine
  # Raised when a method cannot produce a usable fit (e.g. non-finite values).
  class FitError < StandardError; end

  LENGTH_CATEGORIES = %i[too_short short medium long].freeze

  module_function

  # Forecast a monthly series. See Selector for the rules and Result for the
  # returned attributes. Raises ArgumentError on invalid input.
  def forecast(values, start_month: 1, horizon: 12, seasonality: :auto, seasonal_indices: nil)
    Selector.new(values, start_month: start_month, horizon: horizon, seasonality: seasonality,
                         seasonal_indices: seasonal_indices).run
  end

  # :green below 10 %, :amber from 10 % to 25 %, :red above 25 %, nil for nil.
  def traffic_light(score)
    Accuracy.traffic_light(score)
  end

  # Length category of a series with n monthly observations (brief 6.1).
  def length_category(n)
    if n < 3 then :too_short
    elsif n < 12 then :short
    elsif n <= 24 then :medium
    else :long
    end
  end
end

require_relative "forecast_engine/stats"
require_relative "forecast_engine/grid"
require_relative "forecast_engine/validation"
require_relative "forecast_engine/accuracy"
require_relative "forecast_engine/seasonality"
require_relative "forecast_engine/methods/simple_exponential_smoothing"
require_relative "forecast_engine/methods/holt"
require_relative "forecast_engine/methods/ma_trend"
require_relative "forecast_engine/methods/seasonal_ma_trend"
require_relative "forecast_engine/methods/decomposition"
require_relative "forecast_engine/methods/holt_winters"
require_relative "forecast_engine/result"
require_relative "forecast_engine/selector"
require_relative "forecast_engine/adjustment"
