module ForecastEngine
  class FitError < StandardError; end

  LENGTH_CATEGORIES = %i[too_short short medium long].freeze

  module_function

  def forecast(values, start_month: 1, horizon: 12, seasonality: :auto, seasonal_indices: nil, method: nil)
    Selector.new(values, start_month: start_month, horizon: horizon, seasonality: seasonality,
                         seasonal_indices: seasonal_indices, method: method).run
  end

  def method_keys = Selector::METHODS.keys

  def method_label(key)
    Selector::METHODS.fetch(key.to_s)::LABEL
  end

  def traffic_light(score)
    Accuracy.traffic_light(score)
  end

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
