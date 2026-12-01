# frozen_string_literal: true

module ForecastEngine
  module Methods
    # MA-trend x seasonal indices, the seasonal candidate for 12 <= n <= 24.
    #
    #   d_t = y_t / S(month of t)                (deseasonalise)
    #   m_t = centred 3-point MA of d_t;  (a, b) = OLS fit of m_t = a + b * t
    #   forecast(h) = (a + b * (n - 1 + h)) * S(month of n - 1 + h)
    #
    # A 3-point MA is used on the deseasonalised series because a 2x12 MA
    # leaves 0-6 values on the 6-18 point training windows of this length
    # category. The indices come from the user, or are estimated on the full
    # series when n = 24.
    class SeasonalMaTrend < MaTrend
      KEY = "ma_trend_seasonal"
      LABEL = "Linear trend on 3-point moving average × seasonal indices"

      attr_reader :seasonal_indices

      def self.fit(values, start_month:, seasonal_indices:, **)
        y = values.map(&:to_f)
        raise ArgumentError, "#{LABEL} needs at least #{MIN_POINTS} observations" if y.size < MIN_POINTS
        raise ArgumentError, "#{LABEL} needs 12 seasonal indices" unless seasonal_indices&.size == 12

        new(y, start_month, seasonal_indices)
      end

      def initialize(series, start_month, seasonal_indices)
        @start_month = start_month
        @seasonal_indices = seasonal_indices
        deseasonalised = series.each_with_index.map { |v, t| v / index_at(t) }
        super(deseasonalised)
      end

      def index_at(t)
        @seasonal_indices[Stats.month_index(@start_month, t)]
      end

      def forecast(horizon)
        (1..horizon).map do |h|
          t = @n - 1 + h
          trend_at(t) * index_at(t)
        end
      end

      def params
        super.merge("moving_average" => "3-point centred, on the deseasonalised series")
      end
    end
  end
end
