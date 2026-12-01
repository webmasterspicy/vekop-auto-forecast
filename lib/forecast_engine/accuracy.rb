# frozen_string_literal: true

module ForecastEngine
  # Hold-out error measures and the traffic-light accuracy indicator
  # (brief 6.4 and 6.5).
  module Accuracy
    MAPE = "MAPE"
    SMAPE = "sMAPE"

    GREEN_BELOW = 10.0
    RED_ABOVE = 25.0

    module_function

    # MAPE is undefined when an actual value is zero, so a series that
    # contains any zero is scored with sMAPE instead (for every candidate).
    def metric_for(values)
      values.any?(&:zero?) ? SMAPE : MAPE
    end

    # Mean absolute percentage error, in percent.
    def mape(actual, forecast)
      check_lengths(actual, forecast)
      terms = actual.each_with_index.map do |a, i|
        raise ArgumentError, "MAPE is undefined when an actual value is zero" if a.zero?

        (a - forecast[i]).abs.to_f / a.abs
      end
      100.0 * Stats.mean(terms)
    end

    # Symmetric MAPE, in percent: mean of 2|a - f| / (|a| + |f|).
    # A period where both actual and forecast are zero counts as 0 error.
    def smape(actual, forecast)
      check_lengths(actual, forecast)
      terms = actual.each_with_index.map do |a, i|
        f = forecast[i]
        denominator = a.abs + f.abs
        denominator.zero? ? 0.0 : 2.0 * (a - f).abs / denominator
      end
      100.0 * Stats.mean(terms)
    end

    def score(metric, actual, forecast)
      case metric
      when MAPE then mape(actual, forecast)
      when SMAPE then smape(actual, forecast)
      else raise ArgumentError, "unknown accuracy metric #{metric.inspect}"
      end
    end

    # green < 10 %, amber 10-25 % (both ends inclusive), red > 25 %.
    def traffic_light(score)
      return nil if score.nil?

      score = Float(score)
      return :green if score < GREEN_BELOW
      return :amber if score <= RED_ABOVE

      :red
    end

    def check_lengths(actual, forecast)
      raise ArgumentError, "actual and forecast differ in length" unless actual.size == forecast.size
      raise ArgumentError, "nothing to score" if actual.empty?
    end
    private_class_method :check_lengths
  end
end
