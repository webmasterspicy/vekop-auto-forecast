# frozen_string_literal: true

module ForecastEngine
  module Methods
    # Classical multiplicative decomposition with a 2x12 centred moving
    # average, the seasonal "regular" method for n > 24 (brief 6.1-6.3).
    #
    #   S(m)  seasonal indices: actual / 2x12 MA averaged per calendar month,
    #         normalised to mean 1 (Seasonality.indices), or the user's indices
    #   d_t = y_t / S(month of t)                         (deseasonalise)
    #   T_t = centred 2x12 MA of d_t                      t = 6 .. n-7
    #   (a, b) = OLS fit of T_t = a + b * t
    #   forecast(h) = (a + b * (n - 1 + h)) * S(month of n - 1 + h)
    #
    # Deseasonalising before the moving average keeps the forecast at the
    # right level when user-entered indices do not average exactly 1.
    # The selector passes the indices in; see Selector for where they come
    # from in the back-test.
    class Decomposition
      KEY = "decomposition"
      LABEL = "Classical multiplicative decomposition (2×12 moving average)"
      MIN_POINTS = 14 # two 2x12 moving-average values are the minimum for a line

      attr_reader :intercept, :slope, :seasonal_indices, :trend

      def self.fit(values, start_month:, seasonal_indices:, **)
        y = values.map(&:to_f)
        raise ArgumentError, "#{LABEL} needs at least #{MIN_POINTS} observations" if y.size < MIN_POINTS
        raise ArgumentError, "#{LABEL} needs 12 seasonal indices" unless seasonal_indices&.size == 12

        new(y, start_month, seasonal_indices)
      end

      def initialize(series, start_month, seasonal_indices)
        @n = series.size
        @start_month = start_month
        @seasonal_indices = seasonal_indices
        deseasonalised = series.each_with_index.map { |v, t| v / index_at(t) }
        @trend = Stats.centred_moving_average2x12(deseasonalised)
        @intercept, @slope = Stats.line_through(@trend)
      end

      def index_at(t)
        @seasonal_indices[Stats.month_index(@start_month, t)]
      end

      def forecast(horizon)
        (1..horizon).map do |h|
          t = @n - 1 + h
          (@intercept + (@slope * t)) * index_at(t)
        end
      end

      def params
        { "intercept" => @intercept, "slope" => @slope, "moving_average" => "2x12 centred, on the deseasonalised series" }
      end
    end
  end
end
