module ForecastEngine
  module Accuracy
    MAPE = "MAPE"
    SMAPE = "sMAPE"

    GREEN_BELOW = 10.0
    RED_ABOVE = 25.0

    module_function

    # MAPE blows up on a zero actual, so score the whole series with sMAPE if any value is zero
    def metric_for(values)
      if values.any?(&:zero?)
        SMAPE
      else
        MAPE
      end
    end

    def mape(actual, forecast)
      check_lengths(actual, forecast)
      terms = actual.each_with_index.map do |a, i|
        raise ArgumentError, "MAPE is undefined when an actual value is zero" if a.zero?

        (a - forecast[i]).abs.to_f / a.abs
      end
      100.0 * Stats.mean(terms)
    end

    def smape(actual, forecast)
      check_lengths(actual, forecast)
      terms = actual.each_with_index.map do |a, i|
        f = forecast[i]
        denominator = a.abs + f.abs
        # a period where both are zero scores as 0 error, not a divide-by-zero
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

    # amber band is inclusive at both ends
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
