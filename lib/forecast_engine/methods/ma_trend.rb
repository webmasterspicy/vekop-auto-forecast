module ForecastEngine
  module Methods
    # linear trend fitted on the centred 3-point moving average
    class MaTrend
      KEY = "ma_trend"
      LABEL = "Linear trend on 3-point moving average"
      MIN_POINTS = 4 # two MA values is the minimum for a line

      attr_reader :intercept, :slope, :moving_average

      def self.fit(values, **)
        y = values.map(&:to_f)
        raise ArgumentError, "#{self::LABEL} needs at least #{MIN_POINTS} observations" if y.size < MIN_POINTS

        new(y)
      end

      def initialize(series)
        @n = series.size
        @moving_average = Stats.centred_moving_average3(series)
        @intercept, @slope = Stats.line_through(@moving_average)
      end

      def trend_at(t)
        @intercept + (@slope * t)
      end

      def forecast(horizon)
        (1..horizon).map { |h| trend_at(@n - 1 + h) }
      end

      def params
        { "intercept" => @intercept, "slope" => @slope, "moving_average" => "3-point centred" }
      end
    end
  end
end
