module ForecastEngine
  module Methods
    # classical multiplicative decomposition with a 2x12 centred MA, the seasonal method for n > 24.
    # deseasonalise before the MA so the level stays right even when user indices don't average to 1.
    class Decomposition
      KEY = "decomposition"
      LABEL = "Classical multiplicative decomposition (2×12 moving average)"
      MIN_POINTS = 14 # two 2x12 MA values is the minimum for a line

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
