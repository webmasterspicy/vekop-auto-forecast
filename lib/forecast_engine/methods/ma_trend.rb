# frozen_string_literal: true

module ForecastEngine
  module Methods
    # Linear trend fitted on the centred 3-point moving average (brief 6.3).
    #
    #   m_t = (y_{t-1} + y_t + y_{t+1}) / 3                     t = 1 .. n-2
    #   (a, b) = OLS fit of m_t = a + b * t
    #   forecast(h) = a + b * (n - 1 + h)
    #
    # SeasonalMaTrend applies the same steps to the deseasonalised series.
    class MaTrend
      KEY = "ma_trend"
      LABEL = "Linear trend on 3-point moving average"
      MIN_POINTS = 4 # two moving-average values are the minimum for a line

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
